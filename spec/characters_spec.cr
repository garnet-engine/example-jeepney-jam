require "spec"
require "../kit"
require "../parts"
require "../actors"
require "../people"

include JeepneyJam

private def sample_looks : Array(Look)
  dice = Dice.new(21)
  looks = Role.values.reject(&.local?).map { |role| People.special(role, dice) }
  looks << People.special(Role::Driver, dice).copy_with(hat: :face_cap)
  80.times { looks << People.local(dice) }
  # Every local option at least once.
  base = People.local(dice)
  {:short, :buzz, :spiky, :long, :bun, :bob, :ponytail}.each { |s| looks << base.copy_with(hair_style: s) }
  {:tee, :polo, :jersey, :uniform, :sando}.each { |s| looks << base.copy_with(shirt_style: s) }
  {:jeans, :shorts, :skirt}.each { |s| looks << base.copy_with(pants_style: s, hair_style: :long) }
  {:umbrella, :bag, :phone, :fan, :bilao, :none}.each { |s| looks << base.copy_with(prop: s) }
  {:none, :cap, :salakot, :towel, :face_cap}.each { |s| looks << base.copy_with(hat: s) }
  {0.85_f32, 1.0_f32, 1.2_f32, 1.35_f32}.each { |g| looks << base.copy_with(girth: g) }
  looks << base.copy_with(hair: 0xb8b2aa)
  looks
end

# A tiny unskinned morph-head GLB: a `skin` triangle pair and an `iris`
# triangle, with two targets on every primitive.
private def synthetic_head_glb : Bytes
  bin = IO::Memory.new
  views = [] of Hash(String, Int32)
  accessors = [] of Hash(String, Int32 | String)
  add = ->(values : Array(Float32), type : String) do
    views << {"buffer" => 0, "byteOffset" => bin.pos.to_i, "byteLength" => values.size * 4}
    values.each { |v| bin.write_bytes(v, IO::ByteFormat::LittleEndian) }
    accessors << {"bufferView" => views.size - 1, "componentType" => 5126, "count" => values.size // (type == "VEC2" ? 2 : 3), "type" => type}
    accessors.size - 1
  end
  add_indices = ->(values : Array(UInt32)) do
    views << {"buffer" => 0, "byteOffset" => bin.pos.to_i, "byteLength" => values.size * 4}
    values.each { |v| bin.write_bytes(v, IO::ByteFormat::LittleEndian) }
    accessors << {"bufferView" => views.size - 1, "componentType" => 5125, "count" => values.size, "type" => "SCALAR"}
    accessors.size - 1
  end
  skin = [0, 0, 0, 0.1, 0, 0, 0, 0.1, 0, 0.1, 0.1, 0].map(&.to_f32)
  iris = [0, 0, 0.05, 0.02, 0, 0.05, 0, 0.02, 0.05].map(&.to_f32)
  prims = [{skin, "skin", [0_u32, 1_u32, 2_u32, 2_u32, 1_u32, 3_u32]}, {iris, "iris", [0_u32, 1_u32, 2_u32]}].map_with_index do |(pos, _, idx), m|
    n = pos.size // 3
    normals = Array(Float32).new(n * 3) { |i| i % 3 == 2 ? 1_f32 : 0_f32 }
    attrs = {"POSITION" => add.call(pos, "VEC3"), "NORMAL" => add.call(normals, "VEC3")}
    attrs["TEXCOORD_0"] = add.call(Array(Float32).new(n * 2, 0.5_f32), "VEC2") if m == 0
    targets = 2.times.map do |t|
      dp = Array(Float32).new(n * 3) { |i| i % 3 == t ? 0.01_f32 * (i // 3 + 1) : 0_f32 }
      dn = Array(Float32).new(n * 3) { |i| i % 3 == 0 ? 0.5_f32 * (t + 1) : 0_f32 }
      {"POSITION" => add.call(dp, "VEC3"), "NORMAL" => add.call(dn, "VEC3")}
    end.to_a
    {"attributes" => attrs, "indices" => add_indices.call(idx), "material" => m, "targets" => targets}
  end
  doc = {"asset" => {"version" => "2.0"}, "nodes" => [{"name" => "head", "mesh" => 0}],
         "meshes" => [{"name" => "head", "primitives" => prims, "extras" => {"targetNames" => ["jaw+", "jaw-"]}}],
         "materials" => [{"name" => "skin"}, {"name" => "iris"}],
         "buffers" => [{"byteLength" => bin.size}], "bufferViews" => views, "accessors" => accessors}.to_json
  doc += " " * ((4 - doc.bytesize % 4) % 4)
  out = IO::Memory.new
  out << "glTF"
  out.write_bytes(2_u32, IO::ByteFormat::LittleEndian)
  out.write_bytes((12 + 8 + doc.bytesize + 8 + bin.size).to_u32, IO::ByteFormat::LittleEndian)
  out.write_bytes(doc.bytesize.to_u32, IO::ByteFormat::LittleEndian)
  out << "JSON" << doc
  out.write_bytes(bin.size.to_u32, IO::ByteFormat::LittleEndian)
  out << "BIN\0"
  out.write(bin.to_slice)
  out.to_slice
end

# A tiny skinned GLB in the people format: nodes `body~top_tee` and
# `top_tee` with two named targets each (dense, sparse or all-zero), a skin
# over the eleven rig joints listed in reverse, and inverse bind matrices
# at known pivots.
private def synthetic_people_glb : Bytes
  bin = IO::Memory.new
  views = [] of Hash(String, Int32)
  view = ->(bytes : Bytes) do
    bin.write(Bytes.new((4 - bin.pos % 4) % 4))
    views << {"buffer" => 0, "byteOffset" => bin.pos.to_i, "byteLength" => bytes.size}
    bin.write(bytes)
    views.size - 1
  end
  floats = ->(values : Array(Float32)) do
    io = IO::Memory.new
    values.each { |v| io.write_bytes(v, IO::ByteFormat::LittleEndian) }
    view.call(io.to_slice)
  end
  uints = ->(values : Array(UInt32)) do
    io = IO::Memory.new
    values.each { |v| io.write_bytes(v, IO::ByteFormat::LittleEndian) }
    view.call(io.to_slice)
  end
  bytes = ->(values : Array(UInt8)) { view.call(Slice.new(values.size) { |i| values[i] }) }
  accessors = [] of JSON::Any
  acc = ->(h : Hash(String, JSON::Any)) { accessors << JSON::Any.new(h); accessors.size - 1 }
  dense = ->(values : Array(Float32), type : String) do
    acc.call({"bufferView" => JSON::Any.new(floats.call(values).to_i64), "componentType" => JSON::Any.new(5126_i64),
              "count" => JSON::Any.new((values.size // {"VEC2" => 2, "VEC3" => 3, "VEC4" => 4, "MAT4" => 16}[type]).to_i64),
              "type" => JSON::Any.new(type)})
  end
  zero = -> { acc.call({"componentType" => JSON::Any.new(5126_i64), "count" => JSON::Any.new(3_i64), "type" => JSON::Any.new("VEC3")}) }
  sparse = ->(index : UInt32, value : Array(Float32)) do
    acc.call({"componentType" => JSON::Any.new(5126_i64), "count" => JSON::Any.new(3_i64), "type" => JSON::Any.new("VEC3"),
              "sparse" => JSON.parse({"count" => 1, "indices" => {"bufferView" => uints.call([index]), "componentType" => 5125},
                                      "values" => {"bufferView" => floats.call(value)}}.to_json)})
  end
  bones = Characters::BONES.reverse
  pivot = ->(bone : String) { Characters::BONES.index(bone).not_nil!.to_f32 * 0.1_f32 }
  ibm = bones.flat_map { |b| [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -pivot.call(b), 0, 1].map(&.to_f32) }
  # Every vertex rides `torso`, which is slot bones.index("torso") in the skin.
  torso = bones.index("torso").not_nil!.to_u8
  prim = ->(targets : Array(Tuple(Int32, Int32))) do
    {"attributes" => {"POSITION" => dense.call([0, 1, 0, 0.1, 1, 0, 0, 1.1, 0].map(&.to_f32), "VEC3"),
                      "NORMAL" => dense.call([0, 0, 1, 0, 0, 1, 0, 0, 1].map(&.to_f32), "VEC3"),
                      "JOINTS_0" => acc.call({"bufferView" => JSON::Any.new(bytes.call([torso, 0_u8, 0_u8, 0_u8] * 3).to_i64),
                                              "componentType" => JSON::Any.new(5121_i64), "count" => JSON::Any.new(3_i64), "type" => JSON::Any.new("VEC4")}),
                      "WEIGHTS_0" => dense.call([1, 0, 0, 0].map(&.to_f32) * 3, "VEC4")},
     "indices" => acc.call({"bufferView" => JSON::Any.new(uints.call([0_u32, 1_u32, 2_u32]).to_i64), "componentType" => JSON::Any.new(5125_i64),
                            "count" => JSON::Any.new(3_i64), "type" => JSON::Any.new("SCALAR")}),
     "material" => 0, "targets" => targets.map { |(p, n)| {"POSITION" => p, "NORMAL" => n} }}
  end
  body = prim.call([{dense.call([0, 0.01, 0, 0, 0.02, 0, 0, 0.03, 0].map(&.to_f32), "VEC3"), zero.call},
                    {sparse.call(1_u32, [0.05_f32, 0_f32, 0_f32]), zero.call}])
  top = prim.call([{zero.call, zero.call}, {sparse.call(2_u32, [0_f32, 0_f32, 0.04_f32]), sparse.call(0_u32, [1_f32, 0_f32, 0_f32])}])
  joints = bones.map { |b| {"name" => b} }
  doc = {"asset" => {"version" => "2.0"},
         "nodes" => [{"name" => "body~top_tee", "mesh" => 0, "skin" => 0}, {"name" => "top_tee", "mesh" => 1, "skin" => 0}] + joints,
         "skins" => [{"joints" => (2...(2 + bones.size)).to_a, "inverseBindMatrices" => dense.call(ibm, "MAT4")}],
         "meshes" => [{"primitives" => [body], "extras" => {"targetNames" => ["weight+", "jaw+"]}},
                      {"primitives" => [top], "extras" => {"targetNames" => ["weight+", "jaw+"]}}],
         "materials" => [{"name" => "skin"}],
         "buffers" => [{"byteLength" => bin.size}], "bufferViews" => views, "accessors" => accessors}.to_json
  doc += " " * ((4 - doc.bytesize % 4) % 4)
  bin.write(Bytes.new((4 - bin.pos % 4) % 4))
  out = IO::Memory.new
  out << "glTF"
  out.write_bytes(2_u32, IO::ByteFormat::LittleEndian)
  out.write_bytes((12 + 8 + doc.bytesize + 8 + bin.size).to_u32, IO::ByteFormat::LittleEndian)
  out.write_bytes(doc.bytesize.to_u32, IO::ByteFormat::LittleEndian)
  out << "JSON" << doc
  out.write_bytes(bin.size.to_u32, IO::ByteFormat::LittleEndian)
  out << "BIN\0"
  out.write(bin.to_slice)
  out.to_slice
end

describe JeepneyJam::Characters::GLB do
  it "loads skinned pieces with sparse, dense and empty morph targets" do
    m = Characters::GLB.load(synthetic_people_glb, "synthetic", "synthetic")
    m.target_names.should eq(%w(weight+ jaw+))
    m.pieces.keys.sort.should eq(%w(body~top_tee top_tee))
    # Pivots from the inverse bind matrices, remapped to the rig's order.
    Characters::BONES.size.times { |b| m.pivots[b].y.should be_close(b * 0.1, 1e-6) }
    body = m.pieces["body~top_tee"].first
    body.joints.each_slice(4) { |j| j[0].should eq(People::TORSO) }
    body.targets.map(&.[0]).should eq([0, 1])
    dense = body.targets[0][1]
    dense.vertices.should eq([0, 1, 2])
    dense.positions[4].should be_close(0.02, 1e-6)
    sparse = body.targets[1][1]
    sparse.vertices.should eq([1])
    sparse.positions.should eq([0.05_f32, 0_f32, 0_f32])
    # An all-zero target is dropped; position and normal lists merge.
    top = m.pieces["top_tee"].first
    top.targets.map(&.[0]).should eq([1])
    merged = top.targets[0][1]
    merged.vertices.should eq([0, 2])
    merged.positions.should eq([0, 0, 0, 0, 0, 0.04].map(&.to_f32))
    merged.normals.should eq([1, 0, 0, 0, 0, 0].map(&.to_f32))
  end
end

describe "a people-format morph base" do
  it "resolves covered skin, morphs its pieces and borrows missing ones rigidly" do
    m = Characters::GLB.load(synthetic_people_glb, "synthetic", "synthetic")
    spec = Characters::Heads::Spec.parse(JSON.parse(%({
      "targets": {"weight+": {"field": "weight", "from": 0, "to": 1, "kind": "body"},
                  "jaw+": {"field": "jaw", "from": 1, "to": 2, "kind": "face"}},
      "sliders": {"weight": {"mean": 0, "sd": 0.5, "lo": -1, "hi": 1}},
      "fields": {"jaw": {"mean": 1, "sd": 0.1, "lo": 0.8, "hi": 1.2}}})))
    deltas = Characters::Morphs.pivot_deltas(JSON.parse(%({"pivots": {"pelvis": [0, 0, 0]},
      "pivot_deltas": {"weight+": {"torso": [0.1, 0, 0]}}})), m.target_names)
    base = Characters::Morphs::Base.new(false, m, m.target_names, spec, deltas)
    base.people?.should be_true
    weights = [1_f32, 0_f32]
    pivots = base.pivots(weights)
    pivots[People::TORSO].x.should be_close(0.1, 1e-6)
    pivots[People::HEAD].should eq(m.pivots[People::HEAD])
    # The tee hides the skin it covers; the glasses come from the crowd body.
    crowd = Characters.crowd.first.name
    outfit = Characters::Outfit.new(crowd, %w(top_tee acc_glasses), 0xffffff, 1_f32, 1_f32, Characters.crowd.first, true)
    layout = base.layout(outfit)
    layout.entries.map(&.follow).uniq.should eq([Characters::Morphs::Follow::Morph, Characters::Morphs::Follow::Rigid])
    layout.entries.first.prim.should be(m.pieces["top_tee"].first)
    codes = layout.regions.map { StaticArray[1_f32, 1_f32, 1_f32, 0.1_f32] }
    c = layout.build(weights, pivots, 1_f32, codes)
    # Morph part, its hull, the borrowed glasses and their hull.
    c.layers.map(&.material).should eq([m.material, Paint::INK, Characters.load(crowd).material, Paint::INK])
    c.layers[0].mesh.positions.to_a.should eq([0, 1, 0, 0.1, 1, 0, 0, 1.1, 0].map(&.to_f32))
    # The borrowed glasses ride the head from the crowd body's head pivot to this person's.
    glasses = Characters.load(crowd).pieces["acc_glasses"].first
    shift = pivots[People::HEAD] - Characters.load(crowd).pivots[People::HEAD]
    c.layers[2].mesh.positions.to_a[1].should be_close(glasses.positions[1] + shift.y, 1e-4)
    # Without the tee the skin chunk shows, and the jaw target moves it.
    bare = base.layout(Characters::Outfit.new(crowd, [] of String, 0xffffff, 1_f32, 1_f32, Characters.crowd.first, true))
    bare.entries.map(&.prim).should eq(m.pieces["body~top_tee"])
    moved = bare.build([1_f32, 0.5_f32], pivots, 1_f32, bare.regions.map { StaticArray[1_f32, 1_f32, 1_f32, 0.1_f32] })
    p = moved.layers[0].mesh.positions.to_a
    p[1].should be_close(1.01, 1e-5)
    p[3].should be_close(0.1 + 0.025, 1e-5)
    p[4].should be_close(1.02, 1e-5)
    moved.layers.size.should eq(2)
  end
end

describe JeepneyJam::Characters::Heads do
  it "reads merged primitives and named morph targets" do
    base = Characters::GLB.load_head(synthetic_head_glb, "synthetic")
    base.vertex_count.should eq(7)
    base.regions.should eq(%w(skin iris))
    base.skin_start.should eq(0)
    base.skin_count.should eq(4)
    base.indices.should eq([0, 1, 2, 2, 1, 3, 4, 5, 6].map(&.to_u32))
    base.target_names.should eq(%w(jaw+ jaw-))
  end

  it "reproduces the base mesh with all-zero weights" do
    base = Characters::GLB.load_head(synthetic_head_glb, "synthetic")
    positions, normals = base.blend([0_f32, 0_f32])
    positions.should eq(base.positions)
    normals.should eq(base.normals)
    # Weights below the threshold are skipped outright.
    base.blend([0.005_f32, 0.009_f32])[0].should eq(base.positions)
  end

  it "adds one target's deltas at weight 1" do
    base = Characters::GLB.load_head(synthetic_head_glb, "synthetic")
    positions, normals = base.blend([0_f32, 1_f32])
    base.vertex_count.times do |v|
      local = v < 4 ? v : v - 4
      3.times do |c|
        delta = c == 1 ? 0.01_f32 * (local + 1) : 0_f32
        positions[v * 3 + c].should be_close(base.positions[v * 3 + c] + delta, 1e-6)
      end
      # Normal (0, 0, 1) + (1, 0, 0), renormalised.
      normals[v * 3].should be_close(0.7071, 1e-4)
      normals[v * 3 + 1].should be_close(0, 1e-6)
      normals[v * 3 + 2].should be_close(0.7071, 1e-4)
    end
  end

  it "maps field values to target weights both ways" do
    spec = Characters::Heads::Spec.parse(JSON.parse(%({
      "targets": {"jaw+": {"field": "jaw", "from": 1.0, "to": 1.12}, "jaw-": {"field": "jaw", "from": 1.0, "to": 0.88}},
      "fields": {"jaw": {"mean": 1.0, "sd": 0.045, "lo": 0.88, "hi": 1.12}},
      "elder": {"jaw": 0.06}, "heavy": {"jaw": 0.12}, "unknown": 3})))
    names = %w(jaw+ jaw- nose+)
    w = spec.weights(names, {"jaw" => 1.06_f32})
    w[0].should be_close(0.5, 1e-5)
    w[1].should eq(0)
    w[2].should eq(0)
    w = spec.weights(names, {"jaw" => 0.91_f32})
    w[0].should eq(0)
    w[1].should be_close(0.75, 1e-5)
    spec.weights(names, {"jaw" => 2_f32})[0].should eq(1)
    # Sampling is deterministic and stays in range; elder and heavy add.
    a = spec.sample(42_u64, false, 0_f32)
    a.should eq(spec.sample(42_u64, false, 0_f32))
    (0.88..1.12).should contain(a["jaw"])
    spec.sample(42_u64, true, 0_f32)["jaw"].should be_close({a["jaw"] + 0.06, 1.12}.min, 1e-5)
    spec.sample(42_u64, false, 0.5_f32)["jaw"].should be_close({a["jaw"] + 0.06, 1.12}.min, 1e-5)
    spec.sample(42_u64, false, 0_f32, {"jaw" => 0.9_f32})["jaw"].should eq(0.9_f32)
  end
end

describe JeepneyJam::Characters do
  it "loads every model with sane rig pivots" do
    (%w(male_slim female_slim) + Characters.crowd.map(&.name)).each do |name|
      m = Characters.load(name)
      p = m.pivots
      p.size.should eq(11)
      (1.4..2.0).should contain(p[People::HEAD].y + 0.3) # neck base plus a head
      p[People::PELVIS].y.should be > p[People::THIGH_L].y
      p[People::THIGH_L].y.should be > p[People::SHIN_L].y
      p[People::SHIN_L].y.should be > 0.3
      p[People::TORSO].y.should be > p[People::PELVIS].y
      p[People::HEAD].y.should be > p[People::ARM_L].y
      p[People::ARM_L].y.should be > p[People::FOREARM_L].y
      p[People::ARM_L].x.should be > 0 # +X is the character's left
      p[People::ARM_R].x.should be < 0
      p[People::THIGH_L].x.should be > 0
      p[People::THIGH_R].x.should be < 0
    end
  end

  it "builds an eleven-piece skinned rig for every look" do
    sample_looks.each do |look|
      bp = People.blueprint(look)
      bp.pieces.size.should eq(People::COUNT)
      bp.pieces.map(&.name).should eq([:pelvis, :torso, :head, :arm_l, :forearm_l, :arm_r, :forearm_r, :thigh_l, :shin_l, :thigh_r, :shin_r])
      bp.pieces.each { |piece| piece.parts.items.should be_empty }
      bp.pieces.each { |piece| piece.colliders.should_not be_empty }
      skin = bp.skin.not_nil!
      draws = skin.call(bp.frames(People.pose(:walk, 0.3)))
      # One draw per layer: each coloured mesh followed by its ink hull, then
      # the hair cards if any.
      character = Characters.model(look)
      draws.size.should eq(character.layers.size)
      draws.map(&.material).should eq(character.layers.map(&.material))
      draws[0].material.should_not eq(Paint::INK)
      draws[1].material.should eq(Paint::INK)
      # A hull shares its mesh's skin binding when it is a morphed person's.
      draws[1].skin.not_nil!.binding.should be(draws[0].skin.not_nil!.binding) if character.shape.nil?
      outfit = Characters.outfit(look)
      draws[0].material.should eq(Characters.load(outfit.model).material) unless outfit.morph
      draws.last.material.should eq(Characters.hair_cards) if character.cards
      draws.each { |d| d.skin.should_not be_nil }
    end
  end

  it "keeps joint indices on the rig and weights normalised" do
    Characters.load(Characters.crowd.first.name).pieces.each_value do |prims|
      prims.each do |prim|
        prim.joints.size.should eq(prim.vertex_count * 4)
        prim.joints.each { |j| j.should be < 11 }
        prim.vertex_count.times do |v|
          sum = (0...4).sum { |s| prim.weights[v * 4 + s] }
          sum.should be_close(1.0, 0.01)
        end
      end
    end
  end

  it "keeps feet on the ground and the rest pose undeformed" do
    sample_looks.first(10).each do |look|
      c = Characters.model(look)
      bp = c.blueprint
      rest = bp.frames(nil)
      # Rest pivots line up with the scaled skeleton: shins hang above the floor.
      shin = rest[People::SHIN_L]
      x, y, z, _ = shin.transform(0_f32, 0_f32, 0_f32)
      y.should be > 0.3
      # Locals fill the street; a special rider is one at a time and may wear
      # more (the free spirit's dreads, layers and hammock).
      c.triangles.should be < (look.role.local? ? 20_000 : 24_000)
    end
  end

  it "shares shapes and characters between identical looks" do
    look = People.local(Dice.new(5))
    Characters.model(look).should be(Characters.model(look))
  end

  it "builds special roles from fixed profiles on the people model" do
    [Role::Husband, Role::Wife, Role::Backpacker, Role::FreeSpirit, Role::Veteran, Role::Driver].each do |role|
      look = People.special(role, Dice.new(1))
      profile = Characters::Profiles.for(role).not_nil!
      outfit = Characters.outfit(look)
      outfit.morph.should be_true
      outfit.body.not_nil!.female.should eq(profile.female)
      c = Characters.model(look)
      c.shape.should be_nil
      # The same role is the same person, whatever the dice.
      c.should be(Characters.model(People.special(role, Dice.new(2))))
    end
    # Profiles pin stature: the husband stands well over the wife.
    husband = Characters.model(People.special(Role::Husband, Dice.new(1)))
    wife = Characters.model(People.special(Role::Wife, Dice.new(1)))
    husband.pivots[People::HEAD].y.should be > wife.pivots[People::HEAD].y + 0.15
  end

  it "overrides a profile's values and builds an on-surface ink shell" do
    look = People.special(Role::Driver, Dice.new(1))
    plain = Characters.model(look)
    napping = Characters.model(look, Characters::Profiles::DRIVER_NAPPING)
    napping.should_not be(plain)
    # Same man (same body and face), different clothes.
    Characters::Profiles::DRIVER_NAPPING.values.should eq(Characters::Profiles::DRIVER.values)
    napping.pivots.should eq(plain.pivots)
    pieces = Characters.outfit(look, Characters::Profiles::DRIVER_NAPPING).pieces
    pieces.should contain("hat_face_cap")
    (pieces.includes?("top_shirtup") || pieces.includes?("top_rolled")).should be_true
    # The shell sits on the skin; the renderer pushes it out in screen space by
    # each normal's length: full width on the body, thinner on face and hands.
    plain.layers[1].material.outline_pixels.should eq(Paint::INK_PIXELS)
    plain.layers[1].mesh.positions.to_a.should eq(plain.layers[0].mesh.positions.to_a)
    normals = plain.layers[1].mesh.normals.not_nil!.to_a
    widths = (0...normals.size // 3).map { |v| Math.sqrt(normals[v * 3] ** 2 + normals[v * 3 + 1] ** 2 + normals[v * 3 + 2] ** 2) }
    widths.max.should be_close(1, 1e-4)
    widths.min.should be_close(Characters::INK_FACE, 0.02)
  end
end

private def male_local(seed : Int32, **changes) : Look
  People.local(Dice.new(seed)).copy_with(hair_style: :short, hair: 0x221a16, prop: :none, hat: :none).copy_with(**changes)
end

private def morph_base : Characters::Morphs::Base
  Characters::Morphs.base(false).not_nil!
end

describe JeepneyJam::Characters::Morphs do
  it "loads a base whose targets all have rules and every morphing piece the same slots" do
    base = morph_base
    base.names.size.should be > 10
    base.deltas.size.should eq(base.names.size)
    base.names.count { |n| base.spec.rules.has_key?(n) }.should eq(base.names.size)
    base.model.pieces.each_value do |prims|
      prims.each do |p|
        p.targets.each { |(slot, t)| slot.should be < base.names.size; t.vertices.max.should be < p.vertex_count }
      end
    end
  end

  it "reproduces the base with all-zero weights" do
    base = morph_base
    look = male_local(3)
    outfit = Characters.outfit(look)
    outfit.morph.should be_true
    layout = base.layout(outfit)
    zero = Array(Float32).new(base.names.size, 0_f32)
    pivots = base.pivots(zero)
    pivots.should eq(base.model.pivots)
    codes = layout.regions.map { StaticArray[1_f32, 1_f32, 1_f32, 0.1_f32] }
    character = layout.build(zero, pivots, 1_f32, codes)
    positions = character.layers[0].mesh.positions.to_a
    normals = character.layers[0].mesh.normals.not_nil!.to_a
    at = 0
    layout.entries.each do |e|
      break unless e.follow.morph?
      n = e.prim.vertex_count * 3
      # Hair cards draw in their own layer, after the first part.
      break if at + n > positions.size
      positions[at, n].should eq(e.prim.positions)
      normals[at, n].each_with_index { |x, i| x.should be_close(e.prim.normals[i], 1e-5) }
      at += n
    end
    at.should be > 0
  end

  it "morphs the pivots with the body" do
    base = morph_base
    t = base.deltas.index { |d| d && d.any? { |v| v.y.abs > 0.01 } }.not_nil!
    weights = Array(Float32).new(base.names.size, 0_f32)
    weights[t] = 0.5_f32
    pivots = base.pivots(weights)
    Characters::BONES.size.times do |b|
      expected = base.model.pivots[b] + base.deltas[t].not_nil![b] * 0.5_f32
      (pivots[b] - expected).length.should be < 1e-5
    end
    # Below the blend threshold, nothing moves.
    weights[t] = 0.005_f32
    base.pivots(weights).should eq(base.model.pivots)
  end

  it "builds sampled locals with their own bodies, faces and draws" do
    base = morph_base
    look = male_local(11)
    a = Characters.model(look)
    a.shape.should be_nil
    a.should be(Characters.model(look))
    draws = a.blueprint.skin.not_nil!.call(a.blueprint.frames(People.pose(:walk, 0.2)))
    draws.size.should eq(a.layers.size)
    # Each mesh is followed by its ink hull over the same vertices; cards last.
    draws.each_with_index do |d, i|
      next unless d.material == Paint::INK
      draws[i - 1].material.should_not eq(Paint::INK)
      d.mesh.vertex_count.should eq(draws[i - 1].mesh.vertex_count)
    end
    draws.count { |d| d.material == Paint::INK }.should eq(a.layers.count { |l| l.material != Paint::INK && l.material != Characters.hair_cards })
    draws.last.material.should eq(Characters.hair_cards) if a.cards
    draws.each { |d| d.skin.not_nil!.binding.joints.size.should eq(d.mesh.vertex_count * 4) }
    a.pivots.should_not eq(base.model.pivots)
    # Same look, same person; another look, another body and face.
    values = Characters::Morphs.values(base, look)
    values.should eq(Characters::Morphs.values(base, look))
    other = Characters::Morphs.values(base, male_local(12))
    values.keys.count { |k| values[k] != other[k] }.should be > 10
    # Stature and weight follow the look's height and girth.
    tall = Characters.model(look.copy_with(height: 1.06_f32))
    short = Characters.model(look.copy_with(height: 0.88_f32))
    tall.pivots[People::HEAD].y.should be > short.pivots[People::HEAD].y + 0.1
    # Elders' bodies are old; nobody else's is very old.
    Characters::Morphs.values(base, look.copy_with(hair: Characters::ELDER_HAIR))["age"].should be > values["age"]
    values["age"].should be <= Characters::Morphs::YOUNG_AGE
  end

  it "fits the colliders and skeleton to the morphed body" do
    thin = Characters.model(male_local(21, girth: 0.85_f32))
    heavy = Characters.model(male_local(21, girth: 1.35_f32))
    {thin, heavy}.each do |c|
      c.scales.each { |s| s.should eq(V.new(1_f32, 1_f32, 1_f32)) }
      c.offsets[People::PELVIS].y.should eq(c.pivots[People::PELVIS].y)
      c.offsets[People::HEAD].should eq(c.pivots[People::HEAD] - c.pivots[People::TORSO])
      # The rest pose puts every bone at its own pivot.
      rest = c.blueprint.frames(nil)
      Characters::BONES.size.times do |b|
        x, y, z, _ = rest[b].transform(0_f32, 0_f32, 0_f32)
        (V.new(x, y, z) - c.pivots[b]).length.should be < 1e-4
      end
    end
    torso = ->(c : Characters::Character) { c.blueprint.pieces[People::TORSO].colliders.first.dimensions }
    # Shoulder width is its own slider, so compare depth and cross-section.
    torso.call(heavy).z.should be > torso.call(thin).z * 1.2
    (torso.call(heavy).x * torso.call(heavy).z).should be > torso.call(thin).x * torso.call(thin).z * 1.15
    # The head collider sits on the person's own head.
    head = heavy.bounds[People::HEAD].not_nil!
    (head[1].y - head[0].y).should be > 0.15
    (head[0].y).should be > -0.2
  end
end
