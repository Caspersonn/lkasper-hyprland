const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const repoRoot = path.resolve(__dirname, "..", "..");

function makeFixture(files) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "lkh-wallpaper-validation-"));
  fs.mkdirSync(path.join(root, "lib"), { recursive: true });
  fs.mkdirSync(path.join(root, "wallpapers", "light"), { recursive: true });
  fs.mkdirSync(path.join(root, "wallpapers", "dark"), { recursive: true });
  fs.copyFileSync(path.join(repoRoot, "lib", "themes.nix"), path.join(root, "lib", "themes.nix"));
  for (const [relativePath, content] of Object.entries(files)) {
    const fullPath = path.join(root, relativePath);
    fs.mkdirSync(path.dirname(fullPath), { recursive: true });
    fs.writeFileSync(fullPath, content);
  }
  return root;
}

function evaluateValidation(fixtureRoot) {
  const expression = `let flake = builtins.getFlake ${JSON.stringify(repoRoot)}; lib = flake.inputs.nixpkgs.lib; lkh = import ${JSON.stringify(path.join(fixtureRoot, "lib", "themes.nix"))} { inherit lib; }; in lkh.validation`;
  const output = execFileSync(
    "nix",
    ["eval", "--impure", "--json", "--expr", expression],
    { encoding: "utf8" }
  );
  return JSON.parse(output);
}

function withFixture(files, callback) {
  const root = makeFixture(files);
  try {
    callback(root);
  } finally {
    fs.rmSync(root, { recursive: true, force: true });
  }
}

test("independent light and dark images with supported extensions pass", () => {
  withFixture(
    {
      "wallpapers/light/beach.png": "light beach",
      "wallpapers/light/ghibli.jpg": "light ghibli",
      "wallpapers/dark/beach.png": "dark beach",
      "wallpapers/dark/ghibli.jpeg": "dark ghibli"
    },
    (root) => {
      assert.deepEqual(evaluateValidation(root), {
        invalidImages: [],
        duplicateImages: []
      });
    }
  );
});

test("a single image in only one mode is valid", () => {
  withFixture(
    {
      "wallpapers/light/solo.png": "only light"
    },
    (root) => {
      assert.deepEqual(evaluateValidation(root), {
        invalidImages: [],
        duplicateImages: []
      });
    }
  );
});

test("unsupported image extensions are reported per mode", () => {
  withFixture(
    {
      "wallpapers/light/beach.png": "ok",
      "wallpapers/light/notes.txt": "invalid",
      "wallpapers/light/.hidden.png": "invalid",
      "wallpapers/dark/photo.webp": "invalid"
    },
    (root) => {
      const result = evaluateValidation(root);
      assert.deepEqual(result.invalidImages, [
        "light/notes.txt",
        "dark/photo.webp"
      ]);
      assert.deepEqual(result.duplicateImages, []);
    }
  );
});

test("duplicate stems in one mode are reported", () => {
  withFixture(
    {
      "wallpapers/light/beach.png": "one",
      "wallpapers/light/beach.jpg": "two",
      "wallpapers/dark/beach.png": "allowed across modes"
    },
    (root) => {
      assert.deepEqual(evaluateValidation(root), {
        invalidImages: [],
        duplicateImages: ["light/beach"]
      });
    }
  );
});

test("duplicate dark stems are reported", () => {
  withFixture(
    {
      "wallpapers/dark/ghibli.png": "one",
      "wallpapers/dark/ghibli.jpeg": "two"
    },
    (root) => {
      assert.deepEqual(evaluateValidation(root), {
        invalidImages: [],
        duplicateImages: ["dark/ghibli"]
      });
    }
  );
});

test("empty mode directories are valid", () => {
  withFixture({}, (root) => {
    assert.deepEqual(evaluateValidation(root), {
      invalidImages: [],
      duplicateImages: []
    });
  });
});
