import 'dart:typed_data';

import 'package:vector_math/vector_math_64.dart';

import 'json.dart';
import 'math.dart';
import 'shape.dart';
import 'skeleton.dart';

const _placing = {'kit', 'at', 'turn'};

/// The kits a recipe uses, placed in rig space (recipe.py's `gear_of`).
class Gear {
  Gear._(this.skeleton, this.first);

  /// Reads the gear [uses] of a clip with [kits]; [first] is the clip's
  /// first key, [poses] its keys and [solved] solves a pose of the clip by
  /// name, for a mover measured from it.
  factory Gear(
    Skeleton skeleton,
    Solved first,
    Object? uses,
    Map<String, Object?> kits, {
    required Iterable<Pose> poses,
    required Solved Function(String pose) solved,
  }) {
    final gear = Gear._(skeleton, first);
    final posed = {for (final pose in poses) ...pose.kitValues.keys};
    for (final useJson in array(uses ?? const [], 'gear')) {
      final use = object(useJson, 'gear use');
      final name = text(use['kit'], 'kit');
      final kit = kits[name] == null
          ? bad('unknown kit $name')
          : object(kits[name], 'kit $name');
      final defaults = object(
        kit['values'] ?? const <String, Object?>{},
        'values',
      );
      final values = <String, Object?>{
        ...defaults,
        for (final MapEntry(:key, :value) in use.entries)
          if (!_placing.contains(key)) key: value,
      };
      // A value some pose sets is read each frame from a slot; one the kit
      // does not declare is not the kit's.
      for (final value in defaults.keys.where(posed.contains)) {
        gear._slots.add((value, number(values[value], 'value $value')));
        values[value] = _Slot(gear._slots.length - 1);
      }
      final placing = _Placing(
        skeleton.index,
        Matrix3.rotationZ(radians(number(use['turn'] ?? 0, 'turn'))),
        vec3(use['at'] ?? const [0, 0, 0], 'at'),
        object(
          _filled(kit['movers'] ?? const <String, Object?>{}, values),
          'movers',
        ),
        solved,
      );
      for (final pieceJson in array(_filled(kit['pieces'], values), 'pieces')) {
        gear.pieces.add(_piece(object(pieceJson, 'piece'), placing));
      }
    }
    return gear;
  }

  final Skeleton skeleton;
  final Solved first;

  /// The frame being placed.
  late Solved now = first;
  final pieces = <Piece>[];

  // Per slot, the value's name and the use's own value of it.
  final _slots = <(String, double)>[];

  /// The slots' values in the frame being placed.
  late final _values = Float64List(_slots.length);

  /// Sets the values of the frame [t] of the way from key [a] to key [b]: a
  /// key that does not set a value has the use's own.
  void blend(Pose a, Pose b, double t) {
    for (var i = 0; i < _slots.length; i++) {
      final (name, own) = _slots[i];
      final from = a.kitValues[name] ?? own, to = b.kitValues[name] ?? own;
      _values[i] = from + (to - from) * t;
    }
  }
}

/// One piece: a unit cube, a unit cylinder (radius 1, height 1 along z) or a
/// unit ball (radius 1), placed by a linear part and an offset in metres.
sealed class Piece {
  Piece(this.colour);

  final String colour;

  PieceShape get shape => switch (this) {
    _Cylinder() => PieceShape.cylinder,
    _Ball() => PieceShape.ball,
    _Box() => PieceShape.box,
  };

  void place(Gear gear, Matrix3 linear, Vector3 offset);
}

class _Cylinder extends Piece {
  _Cylinder(super.colour, this._a, this._b, this._r);

  final _Point _a, _b;
  final _Number _r;
  final _pa = Vector3.zero();
  final _pb = Vector3.zero();
  final _axis = Vector3.zero();
  final _side = Vector3.zero();
  final _up = Vector3.zero();

  @override
  void place(Gear gear, Matrix3 linear, Vector3 offset) {
    _a.eval(gear, gear.now, _pa);
    _b.eval(gear, gear.now, _pb);
    offset
      ..setFrom(_pa)
      ..add(_pb)
      ..scale(0.5);
    _pb.sub(_pa);
    _axis
      ..setFrom(_pb)
      ..normalize();
    _axis.z.abs() < 0.9 ? _up.setValues(0, 0, 1) : _up.setValues(1, 0, 0);
    _axis.crossInto(_up, _side);
    _side.normalize();
    _axis.crossInto(_side, _up);
    final r = _r.of(gear);
    _side.scale(r);
    _up.scale(r);
    linear.setColumns(_side, _up, _pb);
  }
}

class _Ball extends Piece {
  _Ball(super.colour, this._at, this._r);

  final _Point _at;
  final _Number _r;

  @override
  void place(Gear gear, Matrix3 linear, Vector3 offset) {
    _at.eval(gear, gear.now, offset);
    final r = _r.of(gear);
    linear.setValues(r, 0, 0, 0, r, 0, 0, 0, r);
  }
}

class _Box extends Piece {
  _Box(super.colour, this._turn, this._size, this._at);

  final Matrix3 _turn;
  final _Vector _size;
  final _Point _at;
  final _scale = Matrix3.zero();
  final _v = Vector3.zero();

  @override
  void place(Gear gear, Matrix3 linear, Vector3 offset) {
    _size.eval(gear, _v);
    _scale.setValues(_v.x, 0, 0, 0, _v.y, 0, 0, 0, _v.z);
    linear
      ..setFrom(_turn)
      ..multiply(_scale);
    _at.eval(gear, gear.now, offset);
  }
}

class _Placing {
  _Placing(this.bones, this.turn, this.at, this.moversJson, this.solved);

  final Map<String, int> bones;
  final Matrix3 turn;
  final Vector3 at;
  final Map<String, Object?> moversJson;
  final Solved Function(String pose) solved;
  final movers = <String, _Mover>{};
}

class _Mover {
  _Mover(this.follows, this.axis, this.along, this.since);

  final _Point follows;
  final _Vector axis, along;

  /// The pose it measures from, or null for the first key.
  final Solved? since;
}

/// A value some pose sets, in place of its `"$name"` while a kit is read.
class _Slot {
  const _Slot(this.index);

  final int index;
}

/// A number of a kit: fixed, or a value the poses set, read each frame.
class _Number {
  _Number(Object? json, String what)
    : _slot = json is _Slot ? json.index : -1,
      _fixed = json is _Slot ? 0 : number(json, what);

  final int _slot;
  final double _fixed;

  double of(Gear gear) => _slot < 0 ? _fixed : gear._values[_slot];
}

class _Vector {
  _Vector(Object? json, String what)
    : _parts = [for (final v in _three(json, what)) _Number(v, what)];

  final List<_Number> _parts;

  void eval(Gear gear, Vector3 out) =>
      out.setValues(_parts[0].of(gear), _parts[1].of(gear), _parts[2].of(gear));
}

List<Object?> _three(Object? json, String what) {
  final list = array(json, what);
  if (list.length != 3) bad('$what needs 3 numbers');
  return list;
}

Object? _filled(Object? value, Map<String, Object?> values) => switch (value) {
  Map<String, Object?>() => {
    for (final MapEntry(:key, :value) in value.entries)
      key: _filled(value, values),
  },
  List<Object?>() => [for (final v in value) _filled(v, values)],
  String() when value.startsWith(r'$') =>
    values.containsKey(value.substring(1))
        ? values[value.substring(1)]
        : bad('unknown value $value'),
  _ => value,
};

Piece _piece(Map<String, Object?> json, _Placing placing) {
  final colour = text(json['colour'] ?? 'gear', 'colour');
  if (json.containsKey('cyl')) {
    final ends = array(json['cyl'], 'cyl');
    if (ends.length != 2) bad('cyl needs two points');
    return _Cylinder(
      colour,
      _point(ends[0], placing),
      _point(ends[1], placing),
      _Number(json['r'], 'r'),
    );
  }
  if (json.containsKey('ball')) {
    return _Ball(
      colour,
      _point(json['ball'], placing),
      _Number(json['r'], 'r'),
    );
  }
  return _Box(
    colour,
    placing.turn,
    _Vector(json['size'], 'size'),
    _point(json['box'], placing),
  );
}

_Point _point(Object? json, _Placing placing) {
  if (json is List<Object?>) {
    return _Fixed(_Vector(json, 'point'), placing.turn, placing.at);
  }
  final spec = object(json, 'point');
  if (spec.containsKey('grips')) {
    return _Grips(_Vector(spec['grips'], 'grips'));
  }
  if (spec.containsKey('hand')) {
    final side = switch (text(spec['hand'], 'hand')) {
      'L' => 0,
      'R' => 1,
      final other => bad('unknown hand $other'),
    };
    return _Hand(side, _Vector(spec['at'], 'at'));
  }
  if (spec.containsKey('foot') || spec.containsKey('bone')) {
    final foot = spec.containsKey('foot');
    final name = foot
        ? switch (text(spec['foot'], 'foot')) {
            'L' || 'R' => 'foot_${spec['foot']}',
            final other => bad('unknown foot $other'),
          }
        : text(spec['bone'], 'bone');
    return _Bone(
      placing.bones[name] ?? bad('unknown bone $name'),
      _Vector(spec['at'], 'at'),
    );
  }
  if (spec.containsKey('between')) {
    final ends = array(spec['between'], 'between');
    if (ends.length != 2) bad('between needs two points');
    return _Between(
      _point(ends[0], placing),
      _point(ends[1], placing),
      _Number(spec['t'], 't'),
    );
  }
  if (spec.containsKey('turn')) {
    final about = array(spec['about'], 'about');
    if (about.length != 2) bad('about needs two points');
    return _Turned(
      _point(spec['turn'], placing),
      _point(about[0], placing),
      _point(about[1], placing),
      _Number(spec['by'], 'by'),
    );
  }
  if (spec.containsKey('aim')) {
    final aim = array(spec['aim'], 'aim');
    if (aim.length != 3) bad('aim needs three points');
    return _Aimed(
      _point(aim[0], placing),
      _point(aim[1], placing),
      _point(aim[2], placing),
      _Vector(spec['at'], 'at'),
    );
  }
  final name = text(spec['with'], 'with');
  final mover = placing.movers[name] ??= switch (placing.moversJson[name]) {
    null => bad('unknown mover $name'),
    final json => _mover(object(json, 'mover $name'), placing),
  };
  return _Moved(_Vector(spec['at'], 'at'), mover, placing);
}

_Mover _mover(Map<String, Object?> json, _Placing placing) => _Mover(
  _point(json['follows'], placing),
  _Vector(json['axis'], 'axis'),
  _Vector(json['along'], 'along'),
  switch (json['from']) {
    null => null,
    final pose => placing.solved(text(pose, 'from')),
  },
);

sealed class _Point {
  void eval(Gear gear, Solved solved, Vector3 out);
}

/// A point of the kit's own, turned and moved where the use puts the kit.
class _Fixed extends _Point {
  _Fixed(this._at, this._turn, this._kitAt);

  final _Vector _at;
  final Matrix3 _turn;
  final Vector3 _kitAt;

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _at.eval(gear, out);
    _turn.transform(out);
    out.add(_kitAt);
  }
}

/// Between the two hands: along the bar, forward of it, above it.
class _Grips extends _Point {
  _Grips(this._grips);

  final _Vector _grips;
  final _g = Vector3.zero();
  final _right = Vector3.zero();
  final _along = Vector3.zero();
  final _forward = Vector3.zero();
  final _up = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _grips.eval(gear, _g);
    gear.skeleton.grip(solved, 0, out);
    gear.skeleton.grip(solved, 1, _right);
    _along
      ..setFrom(out)
      ..sub(_right)
      ..normalize();
    _up
      ..setValues(0, 0, 1)
      ..addScaled(_along, -_along.z)
      ..normalize();
    _up.crossInto(_along, _forward);
    out
      ..add(_right)
      ..scale(0.5)
      ..addScaled(_along, _g.x)
      ..addScaled(_forward, _g.y)
      ..addScaled(_up, _g.z);
  }
}

/// From where one hand holds: along the fingers, out of the palm, across it.
class _Hand extends _Point {
  _Hand(this._side, this._at);

  final int _side;
  final _Vector _at;
  final _v = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _at.eval(gear, _v);
    gear.skeleton.grip(solved, _side, out, from: _v);
  }
}

/// From a bone's head, in the bone's own frame; a foot's is its ankle.
class _Bone extends _Point {
  _Bone(this._bone, this._at);

  final int _bone;
  final _Vector _at;
  final _v = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _at.eval(gear, _v);
    gear.skeleton.bonePoint(solved, _bone, _v, out);
  }
}

class _Between extends _Point {
  _Between(this._a, this._b, this._t);

  final _Point _a, _b;
  final _Number _t;
  final _end = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _a.eval(gear, solved, out);
    _b.eval(gear, solved, _end);
    _end.sub(out);
    out.addScaled(_end, _t.of(gear));
  }
}

/// A point turned about the axis from one point toward another, by degrees,
/// right-handed.
class _Turned extends _Point {
  _Turned(this._point, this._a, this._b, this._by);

  final _Point _point, _a, _b;
  final _Number _by;
  final _from = Vector3.zero();
  final _axis = Vector3.zero();
  final _turn = Matrix3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _a.eval(gear, solved, _from);
    _b.eval(gear, solved, _axis);
    _axis.sub(_from);
    setRotationAxis(_turn, _axis, radians(_by.of(gear)));
    _point.eval(gear, solved, out);
    out.sub(_from);
    _turn.transform(out);
    out.add(_from);
  }
}

/// A point in a frame at one point whose z axis points toward a second and
/// whose x axis is toward a third, made square to z (y = z × x).
class _Aimed extends _Point {
  _Aimed(this._from, this._to, this._up, this._at);

  final _Point _from, _to, _up;
  final _Vector _at;
  final _x = Vector3.zero();
  final _y = Vector3.zero();
  final _z = Vector3.zero();
  final _v = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _from.eval(gear, solved, out);
    _to.eval(gear, solved, _z);
    _up.eval(gear, solved, _x);
    _z
      ..sub(out)
      ..normalize();
    _x.sub(out);
    _x
      ..addScaled(_z, -_x.dot(_z))
      ..normalize();
    _z.crossInto(_x, _y);
    _at.eval(gear, _v);
    out
      ..addScaled(_x, _v.x)
      ..addScaled(_y, _v.y)
      ..addScaled(_z, _v.z);
  }
}

/// How far the mover's point has moved along its axis since the first key,
/// or since its `from` pose, as a shift along `along`. The followed point is
/// always taken at the frame being placed, as recipe.py does.
class _Moved extends _Point {
  _Moved(this._at, this._mover, _Placing placing)
    : _turn = placing.turn,
      _kitAt = placing.at;

  final _Vector _at;
  final _Mover _mover;
  final Matrix3 _turn;
  final Vector3 _kitAt;
  final _now = Vector3.zero();
  final _since = Vector3.zero();
  final _axis = Vector3.zero();
  final _along = Vector3.zero();

  @override
  void eval(Gear gear, Solved solved, Vector3 out) {
    _mover.follows.eval(gear, gear.now, _now);
    _mover.follows.eval(gear, _mover.since ?? gear.first, _since);
    _now.sub(_since);
    _mover.axis.eval(gear, _axis);
    _turn.transform(_axis);
    _mover.along.eval(gear, _along);
    _at.eval(gear, out);
    out.addScaled(_along, _now.dot(_axis));
    _turn.transform(out);
    out.add(_kitAt);
  }
}
