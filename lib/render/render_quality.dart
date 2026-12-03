/// How much the renderer may spend on a frame. The game lowers it for the
/// rest of the session when the frame rate stays low (UmbraGame.update);
/// drawing code reads [reduced] to skip what the eye misses least: half
/// the grass, glows, second soft passes and film grain.
abstract final class RenderQuality {
  static bool reduced = false;
}
