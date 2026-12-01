/// An interactive viewer for 3D models made of named parts, drawn on the CPU
/// with `Canvas.drawVertices`: the user turns and zooms the model and taps
/// or scrubs its parts, and a skinned model can play a looped animation.
///
/// An app loads a [Model3D] with [Model3D.fromGlb] from a binary glTF 2.0
/// file, or [Model3D.fromMesh] from raw geometry, and may merge several with
/// [Model3D.joined]. It shows the model with a [ModelViewer], colouring parts
/// by name, and moves the camera through a [ModelViewerController] when it
/// needs to (reset, `animateTo`).
///
/// ## Parts
///
/// A part is every mesh node of one name, the node's own or its mesh's;
/// [Model3D.partNames] lists them. A model holds at most 65,536 vertices, the
/// limit of `Canvas.drawVertices`' 16-bit indices. A file that needs a glTF
/// extension or uses sparse accessors is refused with a [FormatException].
/// Screen readers get only [ModelViewer.semanticLabel], so an app that lets
/// users pick parts should also offer them as a list.
///
/// ## Animation
///
/// A [ModelMotion] gives, per moment, one row-major 3x4 matrix per joint in
/// model space and the points to ring on the model. Its joint count must be
/// the model's [Model3D.jointCount]. A glTF file binds vertices to joints
/// with `JOINTS_0` and `WEIGHTS_0`; [Model3D.fromMesh] binds each vertex to
/// one joint. [ModelClip.parse] reads a baked clip file (its byte format is
/// on [ModelClip.parse]); a clip marks no points. forge_motion's `Motion`
/// has the members of a [ModelMotion] and is shown through a small wrapper
/// in the app.
///
/// ## Stills
///
/// [renderModelStill] draws a model once, off screen, into a `dart:ui`
/// `Image` of a given pixel size: in its rest pose or posed by a
/// [ModelMotion] at a moment, with part colours and a camera framing that
/// pose. It is for thumbnails; the caller caches the image and disposes it.
///
/// ## App setup
///
/// None: no plugins and no platform code. Unset colours come from the
/// theme.
library;

export 'src/clip.dart' show ModelClip;
export 'src/model.dart' show Model3D;
export 'src/motion.dart';
export 'src/render/model_still.dart' show renderModelStill;
export 'src/widget/model_viewer.dart';
export 'src/widget/model_viewer_controller.dart';
