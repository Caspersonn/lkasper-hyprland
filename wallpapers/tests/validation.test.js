const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const repoRoot = path.resolve(__dirname, "..", "..");
const themesSource = fs.readFileSync(path.join(repoRoot, "lib", "themes.nix"), "utf8");

function makeFixture({ pairs, files, palettes }) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "lkh-wallpapers-"));
  fs.mkdirSync(path.join(root, "lib"), { recursive: true });
  fs.writeFileSync(path.join(root, "lib", "themes.nix"), themesSource);
  const wallpaperRoot = path.join(root, "wallpapers");
  fs.mkdirSync(path.join(wallpaperRoot, "light"), { recursive: true });
  fs.mkdirSync(path.join(wallpaperRoot, "dark"), { recursive: true });
  fs.mkdirSync(path.join(wallpaperRoot, "palettes"), { recursive: true });
  fs.writeFileSync(path.join(wallpaperRoot, "pairs.nix"), pairs);
  for (const file of files) {
    fs.writeFileSync(path.join(wallpaperRoot, file), "");
  }
  for (const file of palettes) {
    fs.writeFileSync(path.join(wallpaperRoot, "palettes", file), "{}");
  }
  return root;
}

function evaluateValidation(root) {
  const expression = `let
    flake = builtins.getFlake ${JSON.stringify(repoRoot)};
    lib = flake.inputs.nixpkgs.lib;
    lkh = import ${JSON.stringify(path.join(root, "lib", "themes.nix"))} {
      inherit lib;
      inputs = {
        nix-colors = {
          lib = {
            conversions = {
              hexToRGBString = _: _: "";
            };
          };
        };
      };
    };
  in lkh.validation`;
  const output = execFileSync("nix", ["eval", "--impure", "--json", "--expr", expression], {
    encoding: "utf8",
  });
  return JSON.parse(output);
}

function withFixture(options, body) {
  const root = makeFixture(options);
  try {
    body(evaluateValidation(root));
  } finally {
    fs.rmSync(root, { recursive: true, force: true });
  }
}

test("valid light and dark paired directories pass validation", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "beach-light.png";
          dark = "beach-dark.png";
        };
      }`,
      files: ["light/beach-light.png", "dark/beach-dark.png"],
      palettes: ["beach-light.json", "beach-dark.json"],
    },
    (validation) => {
      assert.deepEqual(validation.unpaired, []);
      assert.deepEqual(validation.duplicated, []);
      assert.deepEqual(validation.missingImages, []);
      assert.deepEqual(validation.missingPalettes, []);
      assert.deepEqual(validation.malformed, []);
    }
  );
});

test("unpaired image in a mode directory is reported with its path", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "beach-light.png";
          dark = "beach-dark.png";
        };
      }`,
      files: ["light/beach-light.png", "dark/beach-dark.png", "light/orphan.png"],
      palettes: ["beach-light.json", "beach-dark.json"],
    },
    (validation) => {
      assert.deepEqual(validation.unpaired, ["light/orphan.png"]);
    }
  );
});

test("duplicate claim names the offending image and pair roles", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "shared-light.png";
          dark = "beach-dark.png";
        };
        ghibli = {
          light = "shared-light.png";
          dark = "ghibli-dark.png";
        };
      }`,
      files: [
        "light/shared-light.png",
        "dark/beach-dark.png",
        "dark/ghibli-dark.png",
      ],
      palettes: ["shared-light.json", "beach-dark.json", "ghibli-dark.json"],
    },
    (validation) => {
      assert.equal(validation.duplicated.length, 1);
      assert.match(validation.duplicated[0], /shared-light\.png/);
      assert.match(validation.duplicated[0], /beach\.light/);
      assert.match(validation.duplicated[0], /ghibli\.light/);
    }
  );
});

test("wrong-role image referenced from the opposite mode directory is rejected", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "beach-dark.png";
          dark = "other-dark.png";
        };
      }`,
      files: ["dark/beach-dark.png", "dark/other-dark.png"],
      palettes: ["beach-dark.json", "other-dark.json"],
    },
    (validation) => {
      assert.deepEqual(validation.missingImages, [
        "beach.light -> beach-dark.png is in the wrong mode directory",
      ]);
      assert.deepEqual(validation.unpaired, ["dark/beach-dark.png"]);
    }
  );
});

test("missing referenced image is reported with pair role and mode path", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "beach-light.png";
          dark = "missing-dark.png";
        };
      }`,
      files: ["light/beach-light.png"],
      palettes: ["beach-light.json", "missing-dark.json"],
    },
    (validation) => {
      assert.deepEqual(validation.missingImages, ["beach.dark -> dark/missing-dark.png"]);
    }
  );
});

test("malformed pair missing a role is reported", () => {
  withFixture(
    {
      pairs: `{
        beach = {
          light = "beach-light.png";
        };
      }`,
      files: ["light/beach-light.png"],
      palettes: ["beach-light.json"],
    },
    (validation) => {
      assert.deepEqual(validation.malformed, ["beach"]);
    }
  );
});
