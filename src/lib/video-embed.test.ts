import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { resolveVideoEmbed } from "./video-embed.ts";

describe("video embedding allowlist", () => {
  const yt = "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ";
  test("accepts the usual YouTube forms and rebuilds the src", () => {
    for (const u of ["https://youtu.be/dQw4w9WgXcQ", "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=5",
      "https://youtube.com/embed/dQw4w9WgXcQ", "https://m.youtube.com/shorts/dQw4w9WgXcQ"]) {
      assert.deepEqual(resolveVideoEmbed(u), { kind: "iframe", src: yt }, u);
    }
  });
  test("accepts Vimeo", () => {
    assert.deepEqual(resolveVideoEmbed("https://vimeo.com/123456789"), { kind: "iframe", src: "https://player.vimeo.com/video/123456789" });
  });
  test("accepts https mp4/webm files", () => {
    assert.equal(resolveVideoEmbed("https://cdn.example.com/a/b.MP4")?.kind, "file");
    assert.equal(resolveVideoEmbed("https://cdn.example.com/a/b.webm")?.kind, "file");
  });
  test("rejects script, data and non-https schemes", () => {
    for (const u of ["javascript:alert(1)", "data:text/html,<script>alert(1)</script>", "http://youtu.be/dQw4w9WgXcQ",
      "http://cdn.example.com/a.mp4", "file:///etc/passwd", "//evil.example/x"]) assert.equal(resolveVideoEmbed(u), null, u);
  });
  test("rejects lookalike and unknown hosts", () => {
    for (const u of ["https://evil-youtube.com/watch?v=dQw4w9WgXcQ", "https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ",
      "https://notvimeo.com/123456789", "https://evil.example/page", "https://evil.example/embed/dQw4w9WgXcQ"]) assert.equal(resolveVideoEmbed(u), null, u);
  });
  test("rejects malformed ids, credentials and oversized input", () => {
    for (const u of ["https://youtu.be/short", "https://www.youtube.com/watch?v=<script>", "https://user:pw@youtu.be/dQw4w9WgXcQ",
      "https://vimeo.com/abc", "", "not a url"]) assert.equal(resolveVideoEmbed(u), null, u);
    assert.equal(resolveVideoEmbed("https://cdn.example.com/" + "a".repeat(3000) + ".mp4"), null);
    assert.equal(resolveVideoEmbed(null), null);
  });
});
