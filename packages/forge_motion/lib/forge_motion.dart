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
/// Rig, kits and recipes are JSON in rig space: z up, the body faces -y, its
/// left is +x, lengths in metres, angles in degrees. [Motion] ignores a
/// field it does not know; `tool/validate.py` refuses one in a pose or a
/// gear use.
///
/// ### Rig
///
/// The joints of one body file, which [MotionRig.fromJson] reads: an app's
/// own tool fits them to its body model and writes them beside it.
///
/// - `bone_names`: exactly these bones, in the order the body file's skin
///   lists its joints: `pelvis`, `lumbar`, `chest`, `neck`, `head`, and per
///   side (`_L`, `_R`) `clavicle`, `upper_arm`, `forearm`, `wrist`, `hand`,
///   `fingers`, `fingertips`, `thumb`, `thigh`, `shin`, `foot`, and the
///   helpers `shoulder`, `elbow`, `hip`, `knee` (at a joint, turned half as
///   far as the bone below it, so a joint that bends far keeps its volume).
/// - `bone_heads`, `bone_tails`: a point per bone, as the body stands at
///   rest (arms hanging, palms forward).
/// - `palms`: the direction each palm faces at rest, left then right.
/// - `metres`: metres per unit of the body file.
///
/// ### Recipe
///
/// One animation: the correct form and the ways it goes wrong.
///
/// - `view`: `[yaw, pitch]` the camera starts from.
/// - `poses`: pose name → pose (see Poses). A pose may `extends` another:
///   it starts from that one and its own fields replace or, for objects,
///   merge into it.
/// - `keys`: `[[seconds, pose name], ...]`, at least two, starting at 0
///   with rising times. The last key repeats the first pose so the loop
///   does not jump (with `travel`, the same pose in the body's frame; a
///   value a kit cycles may end whole cycles on). A pose given twice in a
///   row is a hold.
/// - `gear`: the kits the body uses, each `{"kit": name, "at"?: [x, y, z],
///   "turn"?: degrees about z, ...values}`: where the kit's origin stands
///   on the floor and the values that replace the kit's.
/// - `travel`: optional `[x, y]` the body moves over the floor per loop
///   (forward is -y), at least 0.25 m (see Travel).
/// - `mistakes`: each `{"line", "status", "ring": [bones], "poses"?,
///   "keys"?, "gear"?}`, or `{"line", "shown": false, "why"}` for one no
///   pose can show. `line` indexes the exercise's list of mistake texts,
///   `ring` names the bones to mark. A mistake's `poses` change fields of
///   the recipe's poses (merged as `extends` does) or add poses; its
///   `keys` and `gear` replace the recipe's. [Motion]'s `mistake` indexes
///   this list.
/// - `status`: `draft`, `review` (rendered, waiting for its check),
///   `approved`, or `fix` with a `note` saying what to fix. A shown mistake
///   has its own `status`. The app decides what it ships; [Motion] ignores
///   the statuses.
///
/// ### Poses
///
/// A pose gives a few targets and the solver does the rest:
///
/// - `pelvis`: where the pelvis joint is, `[x, y, z]`.
/// - `pelvis_rot`: `[pitch, yaw, roll]`; pitch leans forward, yaw turns
///   left.
/// - `lumbar`, `chest`, `neck`, `head`: `[pitch, yaw, roll]` against the
///   bone below, or one number for pitch alone.
/// - `clavicle`: `[elevation, protraction]` of the shoulders.
/// - `hand`: `{pos, fingers, palm, curl?, hold?, thumb?, rel?}`. `pos` is
///   the grip point, `fingers` and `palm` the directions the fingers point
///   and the palm faces, `curl` how far the fingers close (0; a bar grip is
///   75). The grip point sits `hold` `[along the fingers, into the palm]`
///   from the wrist, by default `[0.064, 0.036]`: where two finger joints
///   curled 75° each close round a 28 mm bar. A bar resting on the fingers
///   moves it (a front squat's rack: `hold` `[0.10, 0.028]`, `curl` 30).
///   `thumb` is `[roll, swing, open?]`, turning the thumb about its base:
///   roll about the fingers' direction toward the palm (default 1.2 ×
///   curl), swing about the palm's normal toward the little finger, to
///   oppose the fingers (0), open about the axis across the palm, away
///   from it (0). A pinch on a plate's rim: `curl` 10, `thumb` `[100, 30]`;
///   across a plate 3.5 cm thick: `curl` 20, `thumb` `[0, 30, 90]`.
/// - `elbow`: the direction the elbow points (`[0.3, 1, -0.3]`).
/// - `foot`: a lifted foot is `{pos, yaw?, pitch?, roll?, rel?}`: the
///   ankle, the toe-out (10), the toes-down angle (0) and how far the sole
///   turns inward (0). A standing foot gives `{"at": [x, y], "floor":
///   height}` in place of `pos`; its pitch lifts the heel with the ball of
///   the foot staying put.
/// - `knee`: the direction the knee points (over the toes). A pose that
///   gives a knee is followed only by poses that give it too.
/// - `values`: `{name: number}` for values its kits declare (see Kits).
///
/// `clavicle`, `hand`, `elbow`, `foot` and `knee` describe the left side and
/// hold for both, mirrored to the right (x negated, a thumb as it is); a
/// `hand_R`, `foot_L` and the like replace one side. A hand or foot with
/// `rel` gives its position, its directions and its elbow or knee in that
/// trunk bone's frame (`pelvis`, `lumbar`, `chest`, `neck` or `head`).
///
/// ### Between keys
///
/// Motion eases in and out only where it rests: at the first and last key,
/// at a hold and where it turns back (the same pose before and after a key).
/// It passes through any other key at speed, so a mid pose shapes the path
/// without a stop. A recipe with `travel` is the exception at its seam (see
/// Travel). A hand moving between two keys keeps the arm's stretch (a
/// straight arm swings straight, not along the chord); a hand at the same
/// `pos` in both keys stays where it is. A thumb given in one of two keys
/// turns from the other's default. A pose's `values` blend as the pose does.
///
/// A standing foot does not slide: it may pivot on the spot (turn) between
/// keys, and it stands somewhere else only after a key that lifts it. Between
/// a standing and a lifted key, or two places, it travels as a lifted foot
/// from where its ankle was. So a body can step, walk, jump and switch sides
/// in one loop. A foot given in a bone (`rel`) cannot step.
///
/// ### Travel
///
/// A recipe with `travel` moves over the floor. Every foot not given in a
/// bone is given in the floor's frame, which moves back under the body at
/// an even speed: at `t` of a loop of `T` seconds a floor point `q` is
/// drawn at `q - travel * t / T`. So a standing foot stays put on the
/// floor, and the last key puts every foot `travel` further on than the
/// first. Its loop runs on through the seam: the first and last key rest
/// only when a key next to them holds, and a clip resting on no key moves
/// evenly, as the floor does, so the feet keep pace with it. The floor shows
/// marks across the travel, `|travel| / n` apart (n the nearest whole number
/// to `|travel| / 0.5 m`, at least 1), moving with it and cut to the floor
/// disc; the disc, the shadow and fixed gear points stay with the body.
///
/// ### Kits
///
/// The kits JSON maps a kit name to a kit: gear designed once and placed by
/// the recipes that name it.
///
/// - `status`: `draft` or `approved`; a recipe in `review` or `approved`
///   uses approved kits only.
/// - `values`: name → default, used anywhere in the kit as `"$name"`. At
///   every frame a use's values are the kit's, then the use's own, then
///   the pose's `values` for the names the kit declares.
/// - `cycle`: optional name → period (such as 360): the last key may end
///   that value a whole number of periods from the first (0 → 360 turns
///   all the way round; blending never wraps).
/// - `pieces`: `{"box": point, "size": [x, y, z]}` (turned with the use),
///   `{"cyl": [point, point], "r": radius}` or `{"ball": point, "r":
///   radius}`, each with a `colour` (`gear` by default): a tone name the
///   app maps to a colour, listed in [MotionMesh.partNames].
/// - `movers`: name → `{"follows": point, "axis": [x, y, z], "along": [x,
///   y, z], "from"?: pose name}`: how far the followed point has moved
///   along `axis` since the first key, or since that pose (solved as at its
///   first key), as a shift along `along`: a weight stack rising as the
///   bar comes down.
///
/// A point is one of:
///
/// - `[x, y, z]` from the kit's origin, turned and moved with the use;
/// - `{"grips": [along the bar, forward of it, above it]}` from half way
///   between the two hands' grip points;
/// - `{"hand": "L" | "R", "at": [along the fingers, out of the palm, across
///   the palm]}` from where that hand holds (a dumbbell's handle runs
///   across the palm);
/// - `{"foot": "L" | "R", "at": [x, y, z]}` from that ankle in the foot's
///   frame (the toes point to -y, the sole faces -z);
/// - `{"bone": rig bone, "at": [x, y, z]}` from that bone's head, in the
///   rig's axes as the body stands at rest, turned with the bone: on
///   `thigh_L`, `[0, 0, -0.2]` is 20 cm down the thigh from the hip;
/// - `{"at": [x, y, z], "with": mover}`: a kit point moved by that mover;
/// - `{"between": [point, point], "t": fraction}`: from the first toward the
///   second, past it above 1. A `t` the poses key lets gear leave the body:
///   a ball between `{"grips": [0, 0, 0]}` and `["$bx", "$by", "$bz"]` by
///   `"$free"` is held while a pose keys `free` 0 and flies where the poses
///   key `bx`, `by`, `bz` while it is 1 (a fixed point stays with the body
///   under `travel`);
/// - `{"turn": point, "about": [point a, point b], "by": degrees}`: turned
///   about the line from a to b, right-handed (counter-clockwise seen from
///   b): a kettlebell flipping onto the forearm, a jump rope's arc;
/// - `{"aim": [from, to, up], "at": [x, y, z]}`: in a frame at `from` whose
///   z points toward `to` and whose x is toward `up`, made square to z (y =
///   z × x): a ring that lies along its strap whatever the hand does.
///
/// ### What is refused
///
/// [Motion] throws [FormatException] for an unknown pose, kit, mover, bone,
/// value, hand or foot; a pose that extends itself; a key that is not
/// `[seconds, pose name]`, fewer than two keys or times that do not rise;
/// travel under 0.25 m; a key that steps a foot given in a bone or drops a
/// knee; a mover measuring from a pose no key uses; `rel` naming a bone
/// outside the trunk; more than 256 joints or 65536 gear vertices; and a rig
/// without exactly the bones above.
///
/// `tool/validate.py` refuses a `rel` outside the trunk, fewer than two keys,
/// times that do not rise and a dropped knee as well, and checks the rest
/// before anything ships: statuses and
/// notes; fields no pose or use may have; a `"$name"` in a kit that the kit
/// does not declare; a value a pose sets that no kit of the recipe declares
/// as a number; that keys start at 0 and end on the first
/// pose; that every mistake line is animated or says why not; and, solved on
/// each body's rig, that every hand and foot reaches its target within
/// 0.5 cm, no box goes under the floor, every piece has a size at the first
/// key and no standing foot slides.
///
/// ## Authoring tools
///
/// `tool/` holds the Python solver this package is a port of (`pose.py`,
/// `recipe.py`) and the tools that check and draw recipes, each opening
/// with its usage: `validate.py` checks recipes and kits, `preview.sh`
/// renders a recipe's key poses or loop through Blender (`render.py`) and
/// lays them out (`sheet.py`), and `golden.py` writes the answers the Dart
/// solver is tested against (`test/fixtures`, a recipe per field). They
/// need python3 with numpy and Pillow, and Blender to render. An app passes
/// its paths: the recipes, its kits, a rig of each body as `Rig` in
/// `pose.py` reads it (fitted by the app's own tool), the body parts to
/// colour and a look JSON of colours (`render.py`, `sheet.py`). It finds
/// the tools in the copy it pins, the `rootUri` of `forge_motion` in its
/// `.dart_tool/package_config.json`. A change to the solver changes both
/// sides and writes `test/fixtures/golden.json` again; `tools/check.sh`
/// compares them.
///
/// ## App setup
///
/// None: no plugins and no platform code.
library;

export 'src/motion.dart' show Motion, MotionMesh, MotionRig;
