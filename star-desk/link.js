// Cmd-click on a link in a terminal: web pages open in the Chrome card, pictures
// and videos in the viewer. This runs on its own, so it only passes the word on to
// the launcher's copy. Without one (another layout) the link opens as it always did.
import { layout, run } from "herdr";

const launcher = node => Boolean(node) && (node.content?.mod === "star-desk" && node.content.props?.role === "launch" && !node.hidden || (node.children ?? []).some(launcher));

export function handleLink({ link }) {
  const what = link.kind === "url" ? ["go", link.url] : ["see", link.path];
  if (!what[1] || !launcher(layout())) return "pass";
  run(`star-desk.${what[0]}-${encodeURIComponent(what[1])}`);
  return "handled";
}
