import { resolveVideoEmbed } from "@/lib/video-embed";

/** Embeds an allowlisted YouTube / Vimeo video or a raw https mp4/webm. Returns null otherwise. */
export function EmbeddedVideo({ url }: { url?: string | null }) {
  const embed = resolveVideoEmbed(url);
  if (!embed) return null;
  if (embed.kind === "file") {
    return (
      <video controls preload="metadata" className="w-full rounded-xl aspect-video bg-black" src={embed.src}>
        متصفحك لا يدعم تشغيل الفيديو.
      </video>
    );
  }
  return (
    <div className="w-full aspect-video rounded-xl overflow-hidden bg-black">
      <iframe
        src={embed.src}
        title="video"
        className="w-full h-full"
        sandbox="allow-scripts allow-same-origin allow-presentation"
        referrerPolicy="strict-origin-when-cross-origin"
        loading="lazy"
        allow="encrypted-media; picture-in-picture"
        allowFullScreen
      />
    </div>
  );
}
