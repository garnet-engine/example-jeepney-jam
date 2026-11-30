require "garnet-physics3d"

module JeepneyJam
  alias P = Garnet::Physics3D

  # Collects inked parts for an assembly: each part draws its toon surface and
  # an ink shell over it (see `MeshBuilder#hull`). Box, sphere and capsule
  # parts can also contribute to a compound collider.
  class Parts
    record Item, shape : Symbol, center : V, size : V, rotation : Q, material : G::Material3D, ink : Bool, collide : Bool,
      mesh : G::Mesh3D? = nil, hull : G::Mesh3D? = nil

    getter items = [] of Item

    def add(shape : Symbol, center : V, size : V, material : G::Material3D, *, rotation : Q = Q.new,
            ink = true, collide = false) : Item
      item = Item.new(shape, center, size, rotation, material, ink, collide)
      @items << item
      item
    end

    # A sculpted mesh (built in its own local frame) with an optional precomputed
    # ink hull, such as `Sculpt#hull`. `scale` multiplies the mesh uniformly per axis.
    def mesh(mesh : G::Mesh3D, center : V, material : G::Material3D, *, hull : G::Mesh3D? = nil, rotation : Q = Q.new,
             scale : V = V.new(1_f32, 1_f32, 1_f32), collide = false) : Item
      item = Item.new(:custom, center, scale, rotation, material, !hull.nil?, collide, mesh, hull)
      @items << item
      item
    end

    def box(center : V, size : V, material, *, rotation : Q = Q.new, ink = true, collide = false) : Item
      add(:box, center, size, material, rotation: rotation, ink: ink, collide: collide)
    end

    def cylinder(center : V, size : V, material, *, rotation : Q = Q.new, ink = true, collide = false) : Item
      add(:cylinder, center, size, material, rotation: rotation, ink: ink, collide: collide)
    end

    def sphere(center : V, size : V, material, *, rotation : Q = Q.new, ink = true, collide = false) : Item
      add(:sphere, center, size, material, rotation: rotation, ink: ink, collide: collide)
    end

    def wedge(center : V, size : V, material, *, rotation : Q = Q.new, ink = true, collide = false) : Item
      add(:wedge, center, size, material, rotation: rotation, ink: ink, collide: collide)
    end

    # A cylinder between two points with the given diameter.
    def rod(a : V, b : V, diameter : Number, material, *, ink = true, collide = false) : Item
      d = b - a
      length = ::Math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z).to_f32
      add(:cylinder, (a + b) * 0.5_f32, V.new(diameter.to_f32, length, diameter.to_f32), material, rotation: Parts.align(UP, d), ink: ink, collide: collide)
    end

    def concat(other : Parts, offset : Mat) : Nil
      other.items.each do |item|
        x, y, z, _ = offset.transform(item.center.x, item.center.y, item.center.z)
        rotation = Parts.matrix_rotation(offset) * item.rotation
        @items << item.copy_with(center: V.new(x, y, z), rotation: rotation)
      end
    end

    @baked : Array(G::Draw3D)? = nil

    # Draws with every part merged into one mesh per material plus one merged
    # ink shell, built once and cached, so an assembly costs a handful of draws.
    def draws(origin : Mat = Mat.identity) : Array(G::Draw3D)
      baked = @baked ||= bake
      return baked if origin == Mat.identity
      baked.map { |d| G::Draw3D.new(d.mesh, origin * d.transform, material: d.material) }
    end

    # Unmerged draws, one per part, for parts that must move independently.
    def loose_draws(origin : Mat = Mat.identity) : Array(G::Draw3D)
      result = [] of G::Draw3D
      @items.each { |item| Parts.draws_for(item, origin, result) }
      result
    end

    private def bake : Array(G::Draw3D)
      sink = Sink.new
      sink.add(self, nil)
      sink.draws
    end

    # Accumulates parts from many pieces into one coloured toon mesh, one
    # merged ink shell and per-material meshes for anything else.
    class Sink
      getter builders = {} of G::Material3D => MeshBuilder
      getter hull = MeshBuilder.new
      getter custom = [] of G::Draw3D

      def add(parts : Parts, frame : Mat?) : Nil
        parts.items.each do |item|
          if item.mesh
            Parts.draws_for(item, frame || Mat.identity, @custom)
            next
          end
          source = Shapes.builder(item.shape)
          Parts.append(@builders[item.material] ||= MeshBuilder.new, source, item.center, item.rotation, item.size, false, frame)
          Parts.append(@hull, source, item.center, item.rotation, item.size, false, frame) if item.ink
        end
      end

      def draws : Array(G::Draw3D)
        result = @custom.dup
        unified = MeshBuilder.new
        @builders.each do |material, b|
          next if b.empty?
          if code = Paint.code(material)
            unified.append_colored(b, code)
          else
            result << G::Draw3D.new(b.build, material: material)
          end
        end
        result << G::Draw3D.new(unified.build, material: Paint::UNIFIED) unless unified.empty?
        result << G::Draw3D.new(@hull.hull, material: Paint::INK) unless @hull.empty?
        result
      end
    end

    # Appends a scaled, rotated, translated copy of a unit shape. Flipped copies
    # reverse the winding for ink shells.
    def self.append(target : MeshBuilder, source : MeshBuilder, center : V, rotation : Q, size : V, flip : Bool, frame : Mat? = nil) : Nil
      base = (target.positions.size // 3).to_u32
      count = source.positions.size // 3
      count.times do |i|
        p = V.new(source.positions[i*3] * size.x, source.positions[i*3 + 1] * size.y, source.positions[i*3 + 2] * size.z)
        n = V.new(source.normals[i*3] / {size.x, 1e-4_f32}.max, source.normals[i*3 + 1] / {size.y, 1e-4_f32}.max,
          source.normals[i*3 + 2] / {size.z, 1e-4_f32}.max)
        n = n.x == 0 && n.y == 0 && n.z == 0 ? UP : n.normalized
        n = n * -1_f32 if flip
        point = center + rotation.rotate(p)
        normal = rotation.rotate(n)
        if f = frame
          x, y, z, _ = f.transform(point.x, point.y, point.z)
          nx, ny, nz, _ = f.transform(normal.x, normal.y, normal.z, 0_f32)
          point = V.new(x, y, z)
          normal = V.new(nx, ny, nz).normalized
        end
        target.vertex(point, normal, source.uvs[i*2], source.uvs[i*2 + 1])
      end
      source.indices.each_slice(3) do |t|
        if flip
          target.triangle(base + t[0], base + t[2], base + t[1])
        else
          target.triangle(base + t[0], base + t[1], base + t[2])
        end
      end
    end

    def self.draws_for(item : Item, origin : Mat, result : Array(G::Draw3D)) : Nil
      if custom = item.mesh
        transform = origin * M::Transform3D.new(item.center, item.rotation, item.size).matrix
        result << G::Draw3D.new(custom, transform, material: item.material)
        item.hull.try { |hull| result << G::Draw3D.new(hull, transform, material: Paint::INK) }
        return
      end
      transform = origin * M::Transform3D.new(item.center, item.rotation, item.size).matrix
      result << G::Draw3D.new(Shapes.mesh(item.shape), transform, material: item.material)
      result << G::Draw3D.new(Shapes.hull(item.shape), transform, material: Paint::INK) if item.ink
    end

    # Collider parts for compound bodies. Rotated parts use their bounding box.
    def colliders : Array(P::ColliderPart)
      @items.select(&.collide).map do |item|
        if custom = item.mesh
          b = custom.bounds
          lo, hi = b.minimum, b.maximum
          half = V.new((hi.x - lo.x) / 2 * item.size.x, (hi.y - lo.y) / 2 * item.size.y, (hi.z - lo.z) / 2 * item.size.z)
          mid = V.new((hi.x + lo.x) / 2 * item.size.x, (hi.y + lo.y) / 2 * item.size.y, (hi.z + lo.z) / 2 * item.size.z)
          next P::ColliderPart.new(:box, Parts.rotated_half(half, item.rotation), item.center + item.rotation.rotate(mid))
        end
        case item.shape
        when :sphere
          P::ColliderPart.new(:sphere, V.new(item.size.x / 2, 0_f32, 0_f32), item.center)
        else
          half = Parts.rotated_half(item.size * 0.5_f32, item.rotation)
          P::ColliderPart.new(:box, half, item.center)
        end
      end
    end

    def self.rotated_half(half : V, q : Q) : V
      m = q.matrix
      ax, ay, az, _ = m.transform(1_f32, 0_f32, 0_f32, 0_f32)
      bx, by, bz, _ = m.transform(0_f32, 1_f32, 0_f32, 0_f32)
      cx, cy, cz, _ = m.transform(0_f32, 0_f32, 1_f32, 0_f32)
      V.new((ax.abs * half.x + bx.abs * half.y + cx.abs * half.z).to_f32.clamp(0.02_f32, 100_f32),
        (ay.abs * half.x + by.abs * half.y + cy.abs * half.z).to_f32.clamp(0.02_f32, 100_f32),
        (az.abs * half.x + bz.abs * half.y + cz.abs * half.z).to_f32.clamp(0.02_f32, 100_f32))
    end

    # Rotation taking +Y onto `direction`.
    def self.align(from : V, direction : V) : Q
      d = direction.normalized
      dot = (from.x * d.x + from.y * d.y + from.z * d.z).clamp(-1_f32, 1_f32)
      return Q.new if dot > 0.99999
      return Q.axis_angle(V.new(1_f32, 0_f32, 0_f32), ::Math::PI.to_f32) if dot < -0.99999
      axis = from.cross(d)
      Q.axis_angle(axis, ::Math.acos(dot).to_f32)
    end

    def self.matrix_rotation(m : Mat) : Q
      # Extract rotation from an orthonormal-with-scale affine matrix.
      ax, ay, az, _ = m.transform(1_f32, 0_f32, 0_f32, 0_f32)
      bx, by, bz, _ = m.transform(0_f32, 1_f32, 0_f32, 0_f32)
      cx, cy, cz, _ = m.transform(0_f32, 0_f32, 1_f32, 0_f32)
      sa = ::Math.sqrt(ax*ax + ay*ay + az*az)
      sb = ::Math.sqrt(bx*bx + by*by + bz*bz)
      sc = ::Math.sqrt(cx*cx + cy*cy + cz*cz)
      m00, m10, m20 = ax / sa, ay / sa, az / sa
      m01, m11, m21 = bx / sb, by / sb, bz / sb
      m02, m12, m22 = cx / sc, cy / sc, cz / sc
      trace = m00 + m11 + m22
      if trace > 0
        s = ::Math.sqrt(trace + 1.0) * 2
        Q.new(((m21 - m12) / s).to_f32, ((m02 - m20) / s).to_f32, ((m10 - m01) / s).to_f32, (0.25 * s).to_f32)
      elsif m00 > m11 && m00 > m22
        s = ::Math.sqrt(1.0 + m00 - m11 - m22) * 2
        Q.new((0.25 * s).to_f32, ((m01 + m10) / s).to_f32, ((m02 + m20) / s).to_f32, ((m21 - m12) / s).to_f32)
      elsif m11 > m22
        s = ::Math.sqrt(1.0 + m11 - m00 - m22) * 2
        Q.new(((m01 + m10) / s).to_f32, (0.25 * s).to_f32, ((m12 + m21) / s).to_f32, ((m02 - m20) / s).to_f32)
      else
        s = ::Math.sqrt(1.0 + m22 - m00 - m11) * 2
        Q.new(((m02 + m20) / s).to_f32, ((m12 + m21) / s).to_f32, (0.25 * s).to_f32, ((m10 - m01) / s).to_f32)
      end
    end
  end

  # Static geometry merged per material, with one merged ink hull.
  class Batch
    @builders = {} of G::Material3D => MeshBuilder
    @hull = MeshBuilder.new

    def box(min : V, max : V, material : G::Material3D, *, transform : Mat? = nil, ink = true, uv = 0.9_f32) : Nil
      (@builders[material] ||= MeshBuilder.new).box(min, max, transform, uv)
      @hull.box(min, max, transform) if ink
    end

    def shape(kind : Symbol, transform : Mat, center : V, size : V, material : G::Material3D,
              rotation : Q = Q.new, ink = false) : Nil
      source = Shapes.builder(kind)
      Parts.append(builder(material), source, center, rotation, size, false, transform)
      Parts.append(@hull, source, center, rotation, size, false, transform) if ink
    end

    def rod(transform : Mat, a : V, b : V, diameter : Number, material : G::Material3D, ink = false) : Nil
      d = b - a
      length = ::Math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z).to_f32
      return if length < 1e-4_f32
      shape(:cylinder, transform, (a + b) * 0.5_f32, V.new(diameter.to_f32, length, diameter.to_f32),
        material, Parts.align(UP, d), ink: ink)
    end

    def builder(material : G::Material3D) : MeshBuilder
      @builders[material] ||= MeshBuilder.new
    end

    def hull_builder : MeshBuilder
      @hull
    end

    def draws : Array(G::Draw3D)
      result = [] of G::Draw3D
      unified = MeshBuilder.new
      @builders.each do |material, builder|
        next if builder.empty?
        if code = Paint.code(material)
          unified.append_colored(builder, code)
        else
          result << G::Draw3D.new(builder.build, material: material)
        end
      end
      result << G::Draw3D.new(unified.build, material: Paint::UNIFIED) unless unified.empty?
      result << G::Draw3D.new(@hull.hull, material: Paint::INK) unless @hull.empty?
      result
    end
  end
end
