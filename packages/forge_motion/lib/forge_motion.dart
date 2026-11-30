/// Plays animation recipes on a skinned body, in pure Dart: each frame it
/// solves the body's pose from a few targets per key and places the gear the
/// body uses, a floor and the body's shadow, as one matrix per joint.
///
/// An app loads three kinds of JSON, usually as assets: the rig of its body
/// model ([MotionRig.fromJson]), its kits and one recipe per animation. A
/// [Motion] is one clip of a recipe on that rig: the correct form, or one of
/// the recipe's mistakes. It throws [FormatException] for what the format
/// does not allow and [ArgumentError] for a mistake that is not shown.
///
/// [Motion] has the members of forge_model_viewer's `ModelMotion`, but this
/// package does not depend on the viewer: the app wraps a [Motion] in its
/// own `ModelMotion` and shows the body model joined with [Motion.gear], a
/// [MotionMesh] whose fields are what `Model3D.fromMesh` takes.
///
/// ## Output
///
/// Everything a [Motion] gives is in the body file's space: y up, the body
/// faces +z, the file's own unit. [Motion.sample] writes a row-major 3x4
/// matrix per joint, [Motion.jointCount] of them: the rig's bones in rig
/// order, then one per gear piece, the floor, the shadow, and one per floor
/// mark of a recipe that travels. Times past [Motion.duration] wrap.
/// [Motion.sampleMarkers] gives the positions of the bones a mistake rings,
/// [Motion.bounds] covers the whole clip and [Motion.view] is the recipe's
/// camera yaw and pitch in degrees.
///
/// ## Format
///
/// Rig, kits and recipes are in rig space: z up, the body faces -y, its left
/// is +x, lengths in metres, angles in degrees.
///
/// - Rig: `bone_names`, `bone_heads`, `bone_tails`, `palms`, and `metres`
///   per unit of the body file.
/// - Recipe: `view`; `poses` by name, where a pose may `extends` another and
///   a side's field, such as `hand`, holds for both sides, mirrored on the
///   right, unless a `hand_L` or `hand_R` is given; `keys` as `[seconds, pose name]`, at least two, with rising
///   times; `gear`, a list of kit uses (`kit`, `at`, `turn` and values that
///   replace the kit's); an optional `travel` on the floor per loop, at
///   least 0.25 m, forward being -y; and `mistakes`, each changing the
///   `poses`, `keys` or `gear` and naming the bones to `ring`.
/// - Kit: `values` used in its fields as `"$name"`, which a pose's own
///   `values` animate; `pieces`, each a `box`, `cyl` or `ball` with a
///   `colour`; and `movers` that slide a point along an axis. A point is
///   fixed, or given from the grips, a hand, a foot or a bone, between,
///   turned about or aimed from other points, or with a mover.
///
/// The format is a port of a Python solver (`pose.py`, `recipe.py`) that is
/// not in this repo. Here its full definition is the readers in
/// `lib/src/skeleton.dart` (poses) and `lib/src/gear.dart` (kits), and
/// `test/fixtures` holds a rig, kits and recipes using every field.
///
/// ## App setup
///
/// None: no plugins and no platform code.
library;

export 'src/motion.dart' show Motion, MotionMesh, MotionRig;
