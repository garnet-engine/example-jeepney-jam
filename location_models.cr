require "./kit"
require "./parts"
require "./actors"
require "./designs"
require "./vehicles"
require "./vendors"

module JeepneyJam
  # Procedural vehicles, architecture, skyline towers, traffic gantries, palm
  # trees, limestone karst cliffs, bangka outrigger boats and props for the
  # Makati/BGC ("CITY") and Coastal ("ISLAND") routes.
  module LocationModels
    extend self

    HALF_PI = (::Math::PI / 2).to_f32
    PI      = ::Math::PI.to_f32
    ACROSS  = Q.axis_angle(JeepneyJam.v(0, 0, 1), HALF_PI)
    ALONG   = Q.axis_angle(JeepneyJam.v(1, 0, 0), HALF_PI)

    # Shared Makati / Coastal paints (wear 0 on Glow = always-on; wear 1..4 = night-scaled).
    LUX_COLORS = [0x1c2028, 0xf2f4f8, 0xb8c0cc, 0x162b4d, 0x6e1824, 0x2c363f, 0xd9c9a8, 0x243b2c]
    SPORT_COLS = [0xe8252c, 0xf7b518, 0x1578e8, 0xf4f5f8, 0x1e2228, 0xff5a18]
    SURF_COLS  = [0x22b8cf, 0xffd43b, 0xff6b6b, 0x51cf66, 0xff922b, 0xf8f9fa, 0x339af0]

    RUBBER    = Paint.toon(0x262426, Finish::Plastic, 2)
    RIM       = Paint.toon(0xd8dfe8, Finish::Chrome, 0)
    CHROME    = Paint.toon(0xe2e8f0, Finish::Chrome, 0)
    DARK      = Paint.toon(0x1c2026, Finish::Plastic, 1)
    GLASS_T   = Paint.toon(0x283a48, Finish::Glass, 0)
    GLASS_SKY = Paint.toon(0x74b2d0, Finish::Glass, 0)
    HEADLIGHT = Paint.toon(0xfff6d2, Finish::Glow, 0)
    TAILLIGHT = Paint.toon(0xff2a28, Finish::Glow, 0)
    GLOW_WARM = Paint.toon(0xffe094, Finish::Glow, 1)
    GLOW_COOL = Paint.toon(0xc8ecff, Finish::Glow, 2)
    GLOW_GOLD = Paint.toon(0xffd274, Finish::Glow, 3)
    GLOW_CYAN = Paint.toon(0x52d6ff, Finish::Glow, 0)
    GLOW_PINK = Paint.toon(0xff52a8, Finish::Glow, 0)
    GLOW_NEON = [GLOW_CYAN, GLOW_WARM, GLOW_PINK, Paint.toon(0x66ff9e, Finish::Glow, 0)]

    STEEL     = Paint.toon(0x2c323c, Finish::Metal, 1)
    ALUMINIUM = Paint.toon(0xb8c2cc, Finish::Metal, 1)
    CONCRETE  = Paint.toon(0xd8d4cc, Finish::Plaster, 1)
    SLATE     = Paint.toon(0x565e6b, Finish::Plaster, 1)
    TRAV      = Paint.toon(0xe5dfd4, Finish::Plaster, 1)
    TEAK      = Paint.toon(0x9a6b3c, Finish::Wood, 1)

    BARK      = Paint.toon(0x7c5a3a, Finish::Wood, 3)
    BARK_DK   = Paint.toon(0x5e4228, Finish::Wood, 4)
    FROND_A   = Paint.toon(0x2f8f3c, Finish::Cloth, 1)
    FROND_B   = Paint.toon(0x46ad42, Finish::Cloth, 1)
    COCONUT   = Paint.toon(0x6e4720, Finish::Wood, 3)
    KARST_A   = Paint.toon(0x6c7276, Finish::Plaster, 4)
    KARST_B   = Paint.toon(0x5a6065, Finish::Plaster, 4)
    JUNGLE_A  = Paint.toon(0x286e34, Finish::Cloth, 2)
    JUNGLE_B  = Paint.toon(0x3a8b3e, Finish::Cloth, 2)
    JUNGLE_C  = Paint.toon(0x1f562a, Finish::Cloth, 2)
    BAMBOO    = Paint.toon(0xc49a5a, Finish::Wood, 2)
    THATCH    = Paint.toon(0xc8a464, Finish::Cloth, 3)
    WHITE_P   = Paint.toon(0xf4f5f6, Finish::Paint, 0)
    YELLOW_P  = Paint.toon(0xf5c418, Finish::Paint, 0)

    BGC_SHOPS = ["CAFE", "BISTRO", "LOUNGE", "BANK", "GALLERY", "FITNESS", "TECH HUB", "BAKERY", "SUSHI BAR", "COFFEE"]
    COAST_SHOPS = [
      "POINT SURF", "REEF DIVE", "BUKO SHACK", "ISLAND HOP",
      "BEACH CAFE", "TIKI GRILL", "KAYAK RENT", "SUNSET BAR",
      "ISLAND TOUR", "WAVE CLUB", "NIPA RESORT", "LAGOON BOATS",
    ]
    BOARD_COLS = [0xff3b5c, 0xffd12a, 0x18c9c9, 0xff7a1a, 0x6ce048, 0x9b5de5, 0xffffff]
    PALM_COLS  = [0x2e8b3c, 0x3fa34d, 0x52b043, 0x247332]
    KARST_COLS = [0x5a5d5e, 0x6b6c68, 0x4d5052, 0x76746c]

    private def v(x, y, z) : V
      JeepneyJam.v(x, y, z)
    end

    private def add_car_wheel(p : Parts, at : V, r : Float32, w : Float32) : Nil
      p.cylinder(at, v(r * 2, w, r * 2), RUBBER, rotation: ACROSS)
      p.cylinder(at, v(r * 1.25, w + 0.03, r * 1.25), RIM, rotation: ACROSS, ink: false)
    end

    # =========================================================================
    # MAKATI / BGC VEHICLES
    # =========================================================================

    def luxury_sedan(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick(LUX_COLORS), Finish::Paint, 0)
      rig.piece(:body, v(0, 0.72, 0), density: 2.2) do |p|
        p.box(v(0, 0.56, 0), v(1.82, 0.56, 4.45), body, collide: true)
        p.box(v(0, 1.06, -0.18), v(1.56, 0.50, 2.15), body, collide: true)
        p.box(v(0, 1.04, -0.18), v(1.60, 0.36, 1.98), GLASS_T, ink: false)
        p.box(v(0, 1.04, 0.90), v(1.48, 0.38, 0.14), GLASS_T, rotation: Q.axis_angle(v(1, 0, 0), -0.45_f32), ink: false)
        p.box(v(0, 1.04, -1.24), v(1.48, 0.36, 0.14), GLASS_T, rotation: Q.axis_angle(v(1, 0, 0), 0.42_f32), ink: false)
        # Grille, chrome accents, headlights, taillights
        p.box(v(0, 0.54, 2.24), v(0.92, 0.24, 0.06), CHROME, ink: false)
        {-0.64, 0.64}.each do |sx|
          p.box(v(sx, 0.62, 2.24), v(0.36, 0.14, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.64, -2.24), v(0.42, 0.13, 0.06), TAILLIGHT, ink: false)
        end
        p.box(v(0, 0.34, 2.22), v(1.80, 0.14, 0.10), DARK, ink: false)
        p.box(v(0, 0.34, -2.22), v(1.80, 0.14, 0.10), DARK, ink: false)
      end
      {-0.88, 0.88}.each do |sx|
        {1.34, -1.34}.each do |sz|
          rig.piece(:wheel, v(sx, 0.33, sz), attach: Attach::Hinge, density: 0.7) do |p|
            add_car_wheel(p, v(sx, 0.33, sz), 0.33_f32, 0.24_f32)
          end
        end
      end
      VehicleDesign.new(:luxury_sedan, rig.blueprint, [] of Seat, 4.55_f32, 1.90_f32, 11.5_f32..16.5_f32, :horn_beep)
    end

    def luxury_suv(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick(LUX_COLORS), Finish::Paint, 0)
      rig.piece(:body, v(0, 0.92, 0), density: 2.8) do |p|
        p.box(v(0, 0.72, 0), v(1.98, 0.72, 4.70), body, collide: true)
        p.box(v(0, 1.38, -0.34), v(1.82, 0.66, 2.85), body, collide: true)
        p.box(v(0, 1.36, -0.34), v(1.86, 0.46, 2.66), GLASS_T, ink: false)
        p.box(v(0, 1.36, 1.08), v(1.74, 0.48, 0.14), GLASS_T, rotation: Q.axis_angle(v(1, 0, 0), -0.32_f32), ink: false)
        # Roof rails
        {-0.78, 0.78}.each { |sx| p.box(v(sx, 1.76, -0.34), v(0.07, 0.08, 2.50), CHROME, ink: false) }
        p.box(v(0, 0.68, 2.36), v(1.12, 0.34, 0.08), CHROME, ink: false)
        {-0.72, 0.72}.each do |sx|
          p.box(v(sx, 0.80, 2.36), v(0.38, 0.16, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.82, -2.36), v(0.42, 0.18, 0.06), TAILLIGHT, ink: false)
        end
        p.box(v(0, 0.38, 2.35), v(1.96, 0.18, 0.12), DARK, ink: false)
        p.box(v(0, 0.38, -2.35), v(1.96, 0.18, 0.12), DARK, ink: false)
      end
      {-0.96, 0.96}.each do |sx|
        {1.42, -1.42}.each do |sz|
          rig.piece(:wheel, v(sx, 0.40, sz), attach: Attach::Hinge, density: 0.9) do |p|
            add_car_wheel(p, v(sx, 0.40, sz), 0.40_f32, 0.28_f32)
          end
        end
      end
      VehicleDesign.new(:luxury_suv, rig.blueprint, [] of Seat, 4.80_f32, 2.04_f32, 11.0_f32..15.5_f32, :horn_beep)
    end

    def sports_coupe(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick(SPORT_COLS), Finish::Paint, 0)
      rig.piece(:body, v(0, 0.58, 0), density: 2.0) do |p|
        p.box(v(0, 0.48, 0), v(1.90, 0.44, 4.30), body, collide: true)
        p.wedge(v(0, 0.56, 1.50), v(1.86, 0.28, 1.30), body)
        p.box(v(0, 0.92, -0.22), v(1.48, 0.42, 1.85), body, collide: true)
        p.box(v(0, 0.90, -0.22), v(1.52, 0.30, 1.70), GLASS_T, ink: false)
        # Rear spoiler
        p.box(v(0, 0.88, -2.02), v(1.76, 0.06, 0.28), DARK)
        {-0.65, 0.65}.each { |sx| p.box(v(sx, 0.78, -2.02), v(0.08, 0.18, 0.14), DARK, ink: false) }
        {-0.68, 0.68}.each do |sx|
          p.box(v(sx, 0.52, 2.16), v(0.38, 0.11, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.54, -2.16), v(0.46, 0.11, 0.06), TAILLIGHT, ink: false)
        end
      end
      {-0.92, 0.92}.each do |sx|
        {1.32, -1.32}.each do |sz|
          rig.piece(:wheel, v(sx, 0.32, sz), attach: Attach::Hinge, density: 0.7) do |p|
            add_car_wheel(p, v(sx, 0.32, sz), 0.32_f32, 0.26_f32)
          end
        end
      end
      VehicleDesign.new(:sports_coupe, rig.blueprint, [] of Seat, 4.40_f32, 1.96_f32, 14.0_f32..19.5_f32, :horn_beep)
    end

    def exec_van(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick([0x1a1e26, 0xf2f4f8, 0xc2c8d2, 0x223044]), Finish::Paint, 0)
      rig.piece(:body, v(0, 1.0, 0), density: 2.9) do |p|
        p.box(v(0, 1.06, -0.10), v(1.94, 1.48, 4.95), body, collide: true)
        p.box(v(0, 1.32, -0.30), v(1.98, 0.60, 3.60), GLASS_T, ink: false)
        p.box(v(0, 1.32, 2.38), v(1.80, 0.64, 0.12), GLASS_T, rotation: Q.axis_angle(v(1, 0, 0), -0.25_f32), ink: false)
        p.box(v(0, 0.72, 2.40), v(1.25, 0.46, 0.08), CHROME, ink: false)
        {-0.72, 0.72}.each do |sx|
          p.box(v(sx, 0.80, 2.40), v(0.36, 0.16, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.86, -2.58), v(0.36, 0.30, 0.06), TAILLIGHT, ink: false)
        end
      end
      {-0.94, 0.94}.each do |sx|
        {1.55, -1.55}.each do |sz|
          rig.piece(:wheel, v(sx, 0.37, sz), attach: Attach::Hinge, density: 0.85) do |p|
            add_car_wheel(p, v(sx, 0.37, sz), 0.37_f32, 0.25_f32)
          end
        end
      end
      VehicleDesign.new(:exec_van, rig.blueprint, [] of Seat, 5.10_f32, 2.02_f32, 10.5_f32..14.8_f32, :horn_beep)
    end

    def bgc_bus(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      livery = Paint.toon(dice.pick([0x1864ab, 0x2b8a3e, 0xd9480f, 0x364fc7]), Finish::Paint, 0)
      rig.piece(:body, v(0, 1.45, 0), density: 4.5) do |p|
        p.box(v(0, 1.55, 0), v(2.26, 2.30, 7.60), WHITE_P, collide: true)
        p.box(v(0, 0.86, 0), v(2.30, 0.88, 7.64), livery, ink: false)
        p.box(v(0, 1.88, 0.10), v(2.30, 0.92, 6.70), GLASS_T, ink: false)
        p.box(v(0, 1.88, 3.82), v(2.10, 1.05, 0.08), GLASS_T, ink: false)
        p.box(v(0, 2.52, 3.82), v(1.50, 0.24, 0.08), Paint.toon(0xffb824, Finish::Glow, 0), ink: false)
        # Roof AC pod
        p.box(v(0, 2.86, -0.30), v(1.50, 0.32, 3.60), ALUMINIUM)
        {-0.82, 0.82}.each do |sx|
          p.box(v(sx, 0.82, 3.83), v(0.38, 0.18, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.95, -3.83), v(0.36, 0.34, 0.06), TAILLIGHT, ink: false)
        end
      end
      {-1.08, 1.08}.each do |sx|
        {2.35, -2.35}.each do |sz|
          rig.piece(:wheel, v(sx, 0.46, sz), attach: Attach::Hinge, density: 1.2) do |p|
            add_car_wheel(p, v(sx, 0.46, sz), 0.46_f32, 0.30_f32)
          end
        end
      end
      VehicleDesign.new(:bgc_bus, rig.blueprint, [] of Seat, 7.80_f32, 2.34_f32, 9.0_f32..12.8_f32, :horn_beep)
    end

    def makati_vehicle(dice : Dice) : VehicleDesign
      r = dice.float
      if r < 0.32
        luxury_sedan(dice)
      elsif r < 0.60
        luxury_suv(dice)
      elsif r < 0.78
        sports_coupe(dice)
      elsif r < 0.92
        exec_van(dice)
      else
        bgc_bus(dice)
      end
    end

    # =========================================================================
    # COASTAL / ISLAND VEHICLES
    # =========================================================================

    def surf_van(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      lower = Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 2)
      board = Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1)
      rig.piece(:body, v(0, 1.0, 0), density: 2.4) do |p|
        p.box(v(0, 0.74, 0), v(1.86, 0.86, 4.35), lower, collide: true)
        p.box(v(0, 1.54, -0.05), v(1.82, 0.76, 4.10), WHITE_P, collide: true)
        p.box(v(0, 1.52, -0.05), v(1.86, 0.48, 3.30), GLASS_SKY, ink: false)
        p.box(v(0, 1.52, 2.04), v(1.66, 0.50, 0.08), GLASS_SKY, ink: false)
        # Roof rack & strapped surfboard
        p.box(v(0, 1.98, -0.10), v(1.50, 0.06, 2.80), CHROME, ink: false)
        p.box(v(-0.34, 2.08, 0.05), v(0.54, 0.09, 2.45), board)
        p.box(v(0.32, 2.08, -0.05), v(0.50, 0.09, 2.25), Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1))
        {-0.64, 0.64}.each do |sx|
          p.cylinder(v(sx, 0.78, 2.19), v(0.28, 0.08, 0.28), HEADLIGHT, rotation: ALONG, ink: false)
          p.box(v(sx, 0.76, -2.19), v(0.30, 0.14, 0.06), TAILLIGHT, ink: false)
        end
      end
      {-0.90, 0.90}.each do |sx|
        {1.32, -1.32}.each do |sz|
          rig.piece(:wheel, v(sx, 0.35, sz), attach: Attach::Hinge, density: 0.8) do |p|
            add_car_wheel(p, v(sx, 0.35, sz), 0.35_f32, 0.24_f32)
          end
        end
      end
      VehicleDesign.new(:surf_van, rig.blueprint, [] of Seat, 4.45_f32, 1.92_f32, 9.0_f32..13.5_f32, :horn_beep)
    end

    def beach_pickup(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick([0xe8590c, 0x1971c2, 0x2f9e44, 0xf08c00, 0xf4efe4, 0xc92a2a]), Finish::Paint, 2)
      board = Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1)
      rig.piece(:body, v(0, 0.85, 0), density: 2.5) do |p|
        p.box(v(0, 0.64, 0), v(1.88, 0.60, 4.65), body, collide: true)
        p.box(v(0, 1.24, 0.42), v(1.76, 0.68, 1.75), body, collide: true)
        p.box(v(0, 1.24, 0.42), v(1.80, 0.44, 1.56), GLASS_SKY, ink: false)
        # Open truck bed with surfboards & cooler
        p.box(v(0, 0.94, -1.38), v(1.66, 0.36, 1.78), DARK, ink: false)
        p.box(v(-0.42, 1.28, -1.32), v(0.52, 0.09, 2.20), board, rotation: Q.axis_angle(v(1, 0, 0), 0.22_f32))
        p.box(v(0.38, 1.08, -1.10), v(0.55, 0.42, 0.45), Paint.toon(0x228be6, Finish::Plastic, 1))
        {-0.68, 0.68}.each do |sx|
          p.box(v(sx, 0.72, 2.34), v(0.34, 0.16, 0.06), HEADLIGHT, ink: false)
          p.box(v(sx, 0.72, -2.34), v(0.28, 0.24, 0.06), TAILLIGHT, ink: false)
        end
      end
      {-0.92, 0.92}.each do |sx|
        {1.42, -1.38}.each do |sz|
          rig.piece(:wheel, v(sx, 0.39, sz), attach: Attach::Hinge, density: 0.85) do |p|
            add_car_wheel(p, v(sx, 0.39, sz), 0.39_f32, 0.26_f32)
          end
        end
      end
      VehicleDesign.new(:beach_pickup, rig.blueprint, [] of Seat, 4.75_f32, 1.94_f32, 9.5_f32..14.0_f32, :horn_beep)
    end

    def island_scooter(dice : Dice) : VehicleDesign
      rig = Vehicles::Rig.new
      body = Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1)
      board = Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1)
      rig.piece(:frame, v(0, 0.56, 0), density: 1.0) do |p|
        p.box(v(0, 0.48, -0.05), v(0.44, 0.36, 1.25), body, collide: true)
        p.box(v(0, 0.86, 0.46), v(0.38, 0.56, 0.22), body)
        p.box(v(0, 0.72, -0.18), v(0.40, 0.14, 0.72), Paint.toon(0x6e4720, Finish::Cloth, 2))
        p.cylinder(v(0, 1.04, 0.44), v(0.06, 0.68, 0.06), CHROME, rotation: ACROSS, ink: false)
        p.cylinder(v(0, 0.98, 0.58), v(0.18, 0.06, 0.18), HEADLIGHT, rotation: ALONG, ink: false)
        # Side-mounted surfboard rack!
        p.box(v(0.38, 0.78, -0.04), v(0.08, 0.48, 1.85), board, rotation: Q.axis_angle(v(0, 0, 1), -0.12_f32))
      end
      {0.58, -0.58}.each do |sz|
        rig.piece(:wheel, v(0, 0.26, sz), attach: Attach::Hinge, density: 0.4) do |p|
          add_car_wheel(p, v(0, 0.26, sz), 0.26_f32, 0.14_f32)
        end
      end
      seats = [Seat.new(v(0, 0.78, -0.12), 0_f32, :straddle)]
      VehicleDesign.new(:island_scooter, rig.blueprint, seats, 1.95_f32, 0.92_f32, 8.5_f32..13.0_f32, :horn_tiny)
    end

    def coastal_vehicle(dice : Dice) : VehicleDesign
      r = dice.float
      if r < 0.32
        surf_van(dice)
      elsif r < 0.58
        beach_pickup(dice)
      elsif r < 0.82
        island_scooter(dice)
      else
        Vehicles.tricycle(dice)
      end
    end

    # =========================================================================
    # MAKATI / BGC ARCHITECTURE & INFRASTRUCTURE
    # =========================================================================

    # Frontage glass/condo tower (5..9 storeys) in lot frame (+Z away from road, -Z toward road).
    # Returns {door_x, door_w, shop_name, height}.
    def build_makati_building(batch : Batch, dice : Dice, t : Mat, width : Float64,
                              walls : Array(Tuple(V, V, Mat)), signs : SignAtlas?) : Tuple(Float32, Float32, String, Float32)
      w = (width / 2 - 0.15).to_f32
      floors = 5 + dice.int(5) # 5..9 storeys
      floor_h = 3.2_f32
      h = floors * floor_h
      depth = dice.range(8.5, 12.5)
      facade_col = Paint.toon(dice.pick([0xdde2ea, 0xc8d0dc, 0x3b4454, 0x485264, 0xe8e2d8, 0x2c3442]), Finish::Plaster, 1)
      glass_col = Paint.toon(dice.pick([0x4d89ad, 0x3b6e8c, 0x5c9eb8, 0x2f546e]), Finish::Glass, 0)
      accent = Paint.toon(dice.pick([0x242a34, 0xc9d2dc, 0x9a6b3c, 0x226688]), Finish::Metal, 1)
      neon = dice.pick(GLOW_NEON)

      batch.box(v(-w, 0, 0), v(w, h, depth), facade_col, transform: t, ink: true)
      walls << {v(-w, 0, 0.05), v(w, h, depth), t}

      # Ground-floor double-height retail/lobby glazing + cantilevered steel canopy
      door_w = 1.6_f32
      door_x = dice.range(-w + 1.4, w - 1.4)
      batch.box(v(-w + 0.35, 0.18, -0.05), v(w - 0.35, 3.35, 0.10), GLOW_WARM, transform: t, ink: false)
      batch.box(v(door_x - door_w / 2, 0.16, -0.08), v(door_x + door_w / 2, 2.75, 0.18), DARK, transform: t, ink: false)
      batch.box(v(-w - 0.05, 3.45, -1.65), v(w + 0.05, 3.72, 0.05), STEEL, transform: t, ink: true)
      batch.box(v(-w + 0.15, 3.40, -1.50), v(w - 0.15, 3.46, -0.10), GLOW_WARM, transform: t, ink: false)

      # Crisp illuminated fascia signboard
      name = dice.pick(BGC_SHOPS)
      board_w = {w * 2 - 0.8_f32, 5.2_f32}.min
      batch.box(v(-board_w / 2, 3.76, -1.68), v(board_w / 2, 4.42, -1.46), Paint.toon(0xfaf4e4, Finish::Glow, 1), transform: t, ink: true)
      if s_atlas = signs
        cx, cy, cz, _ = t.transform(0_f32, 4.09_f32, -1.70_f32)
        rx, ry, rz, _ = t.transform(-1_f32, 0_f32, 0_f32, 0_f32)
        nx, ny, nz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
        s_atlas.quad(batch.builder(s_atlas.material), name, V.new(cx, cy, cz),
          V.new(rx, ry, rz).normalized, UP, V.new(nx, ny, nz).normalized, board_w - 0.3_f32, 0.50_f32)
      end

      # Curtain-wall upper floors with staggered night-lit office windows
      bays = {(w * 2 / 2.2).to_i, 2}.max
      bay_w = (w * 2 - 0.6_f32) / bays
      (1...floors).each do |f|
        y0 = f * floor_h + 0.55_f32
        y1 = y0 + 2.15_f32
        batch.box(v(-w - 0.06, f * floor_h - 0.12, -0.14), v(w + 0.06, f * floor_h + 0.10, 0.08), accent, transform: t, ink: false)
        bays.times do |i|
          x0 = -w + 0.35_f32 + i * bay_w
          x1 = x0 + bay_w - 0.22_f32
          roll = dice.float
          pane = if roll < 0.32
                   GLOW_WARM
                 elsif roll < 0.52
                   GLOW_COOL
                 elsif roll < 0.64
                   GLOW_GOLD
                 else
                   glass_col
                 end
          batch.box(v(x0, y0, -0.06), v(x1, y1, 0.04), pane, transform: t, ink: false)
        end
      end

      # Architectural crown + glowing skyline trim strip
      batch.box(v(-w - 0.10, h, -0.18), v(w + 0.10, h + 0.65, depth + 0.10), STEEL, transform: t, ink: true)
      batch.box(v(-w - 0.14, h + 0.22, -0.22), v(w + 0.14, h + 0.44, -0.16), neon, transform: t, ink: false)

      {door_x, door_w, name, h}
    end

    # Tall skyline hinterland tower (9..16 storeys) with glowing night office bands & crown.
    def build_bgc_hinterland_tower(batch : Batch, dice : Dice, t : Mat, width : Float64, depth : Float64) : Nil
      w = (width / 2).to_f32
      floors = 9 + dice.int(8)
      h = floors * 3.3_f32
      wall = Paint.toon(dice.pick([0x2d3544, 0x3b485c, 0x4b586c, 0x263448, 0x566478]), Finish::Plaster, 1)
      glass = Paint.toon(dice.pick([0x3c7696, 0x4b89ad, 0x2d5874]), Finish::Glass, 0)
      neon = dice.pick(GLOW_NEON)

      batch.box(v(-w, 0, 0), v(w, h, depth), wall, transform: t, ink: false)
      # Horizontal glass/lit ribbons on front & side facades
      (2...floors).each do |f|
        next unless dice.chance?(0.78)
        y = f * 3.3_f32 + 0.6_f32
        mat = dice.chance?(0.55) ? (dice.chance?(0.6) ? GLOW_WARM : GLOW_COOL) : glass
        batch.box(v(-w + 0.4, y, -0.05), v(w - 0.4, y + 1.85, 0.04), mat, transform: t, ink: false)
        batch.box(v(-w - 0.05, y, 0.5), v(-w + 0.04, y + 1.85, depth - 0.5), mat, transform: t, ink: false)
        batch.box(v(w - 0.04, y, 0.5), v(w + 0.05, y + 1.85, depth - 0.5), mat, transform: t, ink: false)
      end
      # Crown parapet + glowing sky-line accent + spire
      batch.box(v(-w - 0.15, h, -0.15), v(w + 0.15, h + 1.1, depth + 0.15), STEEL, transform: t, ink: false)
      batch.box(v(-w - 0.20, h + 0.42, -0.20), v(w + 0.20, h + 0.72, -0.12), neon, transform: t, ink: false)
      if dice.chance?(0.55)
        batch.box(v(-0.18, h + 1.1, depth / 2 - 0.18), v(0.18, h + 6.5, depth / 2 + 0.18), ALUMINIUM, transform: t, ink: false)
        batch.shape(:sphere, t, v(0, h + 6.6, depth / 2), v(0.45, 0.45, 0.45), TAILLIGHT)
      end
    end

    # Modern sleek BGC boulevard streetlamp reaching over the avenue.
    def build_bgc_streetlamp(batch : Batch, t : Mat, side : Int32) : Nil
      reach = (-side * 2.4).to_f32
      batch.shape(:cylinder, t, v(0, 3.8, 0), v(0.22, 7.6, 0.22), STEEL, ink: false)
      batch.box(v(-0.24, 0, -0.24), v(0.24, 0.65, 0.24), SLATE, transform: t, ink: false)
      batch.rod(t, v(0, 7.35, 0), v(reach, 7.65, 0), 0.12, STEEL)
      batch.box(v(reach - 0.45, 7.52, -0.18), v(reach + 0.45, 7.72, 0.18), STEEL, transform: t, ink: false)
      batch.box(v(reach - 0.36, 7.46, -0.14), v(reach + 0.36, 7.54, 0.14), GLOW_WARM, transform: t, ink: false)
    end

    # Overhead Makati traffic signal gantry spanning across the wide avenue.
    # Static gantry structure goes into `batch`; dynamic signal bulbs are returned
    # as world positions + yaw so Town can toggle red/yellow/green live!
    def build_traffic_gantry(batch : Batch, t : Mat, hw : Float64) : Array(V)
      span = (hw + 1.4).to_f32
      {-span, span}.each do |sx|
        batch.shape(:cylinder, t, v(sx, 3.4, 0), v(0.34, 6.8, 0.34), STEEL, ink: true)
        batch.box(v(sx - 0.42, 0, -0.42), v(sx + 0.42, 0.55, 0.42), CONCRETE, transform: t, ink: false)
      end
      batch.box(v(-span - 0.2, 6.35, -0.18), v(span + 0.2, 6.72, 0.18), STEEL, transform: t, ink: true)
      # Two overhead signal housings hanging over the forward lanes (-X is right/forward side)
      heads = [] of V
      {-hw.to_f32 * 0.55_f32, -hw.to_f32 * 0.20_f32, hw.to_f32 * 0.35_f32}.each do |hx|
        batch.box(v(hx - 0.26, 5.10, -0.22), v(hx + 0.26, 6.38, 0.22), DARK, transform: t, ink: true)
        # Visor hoods facing approaching driver (-Z)
        {6.10_f32, 5.74_f32, 5.38_f32}.each do |hy|
          batch.box(v(hx - 0.22, hy + 0.12, -0.42), v(hx + 0.22, hy + 0.18, -0.20), STEEL, transform: t, ink: false)
        end
        wx, wy, wz, _ = t.transform(hx, 5.74_f32, -0.24_f32)
        heads << V.new(wx, wy, wz)
      end
      heads
    end

    def bgc_prop(dice : Dice) : PropDesign
      r = dice.int(4)
      bp = Blueprint.new
      p = Parts.new
      case r
      when 0
        # Sleek concrete planter with ornamental palm bush
        p.box(v(0, 0.38, 0), v(1.10, 0.76, 1.10), TRAV, collide: true)
        p.sphere(v(0, 1.02, 0), v(1.15, 0.78, 1.15), FROND_A)
        p.sphere(v(0.24, 1.15, -0.18), v(0.70, 0.55, 0.70), FROND_B, ink: false)
        bp.add(:planter, p, V.new, density: 1.4)
        PropDesign.new(:bgc_planter, bp, v(0.6, 0.7, 0.6))
      when 1
        # Upscale cafe umbrella bistro set
        p.cylinder(v(0, 0.38, 0), v(0.08, 0.76, 0.08), STEEL, collide: true)
        p.cylinder(v(0, 0.76, 0), v(0.86, 0.06, 0.86), TRAV)
        p.cylinder(v(0, 1.65, 0), v(0.05, 1.90, 0.05), STEEL)
        p.cylinder(v(0, 2.52, 0), v(2.10, 0.18, 2.10), Paint.toon(dice.pick([0xf4efe4, 0x1e4068, 0x2b6e44]), Finish::Cloth, 1))
        bp.add(:bistro, p, V.new, density: 1.0)
        PropDesign.new(:bgc_bistro, bp, v(0.7, 1.3, 0.7))
      when 2
        # Illuminated sidewalk digital kiosk / bollard
        p.box(v(0, 1.05, 0), v(0.95, 2.10, 0.24), STEEL, collide: true)
        p.box(v(0, 1.18, 0.14), v(0.76, 1.36, 0.04), dice.pick(GLOW_NEON), ink: false)
        p.box(v(0, 1.18, -0.14), v(0.76, 1.36, 0.04), dice.pick(GLOW_NEON), ink: false)
        bp.add(:kiosk, p, V.new, density: 1.3)
        PropDesign.new(:bgc_kiosk, bp, v(0.55, 1.1, 0.25))
      else
        # Stainless recycling bin + bollard
        p.cylinder(v(0, 0.50, 0), v(0.52, 1.00, 0.52), ALUMINIUM, collide: true)
        p.cylinder(v(0, 1.02, 0), v(0.56, 0.08, 0.56), STEEL)
        p.cylinder(v(0.55, 0.42, 0), v(0.18, 0.84, 0.18), STEEL, collide: true)
        p.cylinder(v(0.55, 0.74, 0), v(0.20, 0.10, 0.20), GLOW_WARM, ink: false)
        bp.add(:bin, p, V.new, density: 1.1)
        PropDesign.new(:bgc_bin, bp, v(0.6, 0.6, 0.4))
      end
    end

    # =========================================================================
    # COASTAL / ISLAND SCENERY, PALMS, KARST, BANGKA BOATS & PROPS
    # =========================================================================

    # Graceful curving coconut palm tree with 8 arched fronds and coconuts (matches Godot port).
    def build_palm_tree(batch : Batch, dice : Dice, t : Mat, height : Float32 = 0_f32) : Nil
      h = height > 0.5_f32 ? height : dice.range(7.5, 12.5)
      lean_dir = dice.range(-PI, PI)
      lean_amt = dice.range(0.18, 0.42)
      trunk_c = Paint.toon(dice.pick([0x8a6544, 0x7a5738, 0x987250]), Finish::Wood, 3)
      leaf_c = Paint.toon(dice.pick(PALM_COLS), Finish::Cloth, 1)
      coco_c = Paint.toon(0x5c3c1e, Finish::Wood, 2)

      segs = 6
      pos = V.new
      step_h = h / segs
      segs.times do |i|
        frac = (i + 1) / segs.to_f32
        dx = ::Math.cos(lean_dir).to_f32 * lean_amt * frac * step_h * 1.4_f32
        dz = ::Math.sin(lean_dir).to_f32 * lean_amt * frac * step_h * 1.4_f32
        nxt = pos + v(dx, step_h, dz)
        diam = (0.26_f32 + (0.13_f32 - 0.26_f32) * frac) * 2.0_f32
        batch.rod(t, pos, nxt, diam, trunk_c)
        pos = nxt
      end

      # Coconuts clustered under the crown
      3.times do |k|
        ca = k * (PI * 2 / 3_f32) + lean_dir
        batch.shape(:sphere, t, pos + v(::Math.cos(ca) * 0.24, -0.22, ::Math.sin(ca) * 0.24), v(0.28, 0.30, 0.28), coco_c)
      end

      # 8 gracefully arching palm fronds fanning radially
      fronds = 8
      fronds.times do |k|
        ang = k * (PI * 2 / fronds) + dice.range(-0.18, 0.18)
        flen = dice.range(2.6, 3.8)
        pitch0 = dice.range(0.22, 0.55)
        fy = Q.axis_angle(UP, ang)
        q1 = fy * Q.axis_angle(v(1, 0, 0), pitch0)
        p1 = pos + q1.rotate(v(0, 0, flen * 0.32))
        t1 = t * Mat.identity.translate(p1.x, p1.y, p1.z) * q1.matrix
        batch.box(v(-0.36, -0.04, -flen * 0.32), v(0.36, 0.04, flen * 0.32), leaf_c, transform: t1, ink: false)

        q2 = fy * Q.axis_angle(v(1, 0, 0), pitch0 + 0.52_f32)
        p2 = pos + q1.rotate(v(0, 0, flen * 0.60)) + q2.rotate(v(0, 0, flen * 0.26))
        t2 = t * Mat.identity.translate(p2.x, p2.y, p2.z) * q2.matrix
        batch.box(v(-0.28, -0.03, -flen * 0.26), v(0.28, 0.03, flen * 0.26), leaf_c, transform: t2, ink: false)
      end
    end

    # Dramatic El Nido jagged limestone karst crags draped in emerald tropical greenery.
    def build_karst_cliff(batch : Batch, dice : Dice, t : Mat, width : Float64, depth : Float64, height : Float64) : Nil
      rock_c = Paint.toon(dice.pick(KARST_COLS), Finish::Plaster, 4)
      rock_dark = Paint.toon(0x3f4346, Finish::Plaster, 4)
      moss_c = Paint.toon(dice.pick(PALM_COLS), Finish::Cloth, 1)
      w = (width * 0.5).to_f32
      d = depth.to_f32
      h = height.to_f32

      peaks = {(width / 4.5).to_i, 2}.max
      peaks.times do |i|
        u = (i + 0.5_f32) / peaks
        px = (-w * 0.72_f32 + (w * 1.44_f32) * u) + dice.range(-0.8, 0.8)
        pw = dice.range(2.6, 4.8)
        pd = dice.range(d * 0.55_f32, d)
        ph = h * dice.range(0.68, 1.12)
        pz = dice.range(0.0, d * 0.35_f32)
        tilt = Q.axis_angle(v(0, 0, 1), dice.range(-0.12, 0.12))
        pt = t * Mat.identity.translate(px, 0_f32, pz) * tilt.matrix
        batch.box(v(-pw * 0.5_f32, 0, 0), v(pw * 0.5_f32, ph, pd), i.even? ? rock_c : rock_dark, transform: pt, ink: false)
        batch.shape(:wedge, pt, v(0, ph + 1.8_f32, pd * 0.45_f32), v(pw * 0.92_f32, 4.2_f32, pd * 0.85_f32),
          rock_c, Q.axis_angle(UP, dice.range(-0.4, 0.4)), ink: false)
        # Lush jungle canopy cap & mid-cliff foliage ledge
        batch.shape(:sphere, pt, v(0, ph + 0.8_f32, pd * 0.35_f32), v(pw * 1.15_f32, 3.2_f32, pd * 0.9_f32), moss_c, ink: false)
        if ph > 10.0_f32
          batch.shape(:sphere, pt, v(dice.range(-pw * 0.3_f32, pw * 0.3_f32), ph * 0.48_f32, -0.3_f32),
            v(pw * 0.85_f32, 2.2_f32, 2.2_f32), moss_c, ink: false)
        end
      end
    end

    # Dense tropical hillside jungle cluster with canopy trees, palms, mossy boulders & blooms.
    def build_tropical_forest(batch : Batch, dice : Dice, t : Mat, width : Float64, depth : Float64) : Nil
      w = (width * 0.5).to_f32
      d = depth.to_f32
      wood_c = Paint.toon(0x6e4a2e, Finish::Wood, 3)
      rock_c = Paint.toon(dice.pick(KARST_COLS), Finish::Plaster, 4)

      trees = dice.int(2) + 2
      trees.times do
        tx = dice.range(-w + 1.0_f32, w - 1.0_f32)
        tz = dice.range(1.0_f32, {d - 1.0_f32, 2.5_f32}.max)
        th = dice.range(5.0, 9.0)
        csz = dice.range(3.8, 6.2)
        leaf_c = Paint.toon(dice.pick(PALM_COLS), Finish::Cloth, 1)
        leaf_c2 = Paint.toon(dice.pick(PALM_COLS), Finish::Cloth, 1)
        batch.box(v(tx - 0.24_f32, 0, tz - 0.24_f32), v(tx + 0.24_f32, th, tz + 0.24_f32), wood_c, transform: t, ink: false)
        batch.shape(:sphere, t, v(tx, th + csz * 0.12_f32, tz), v(csz, csz * 0.72_f32, csz), leaf_c, ink: false)
        batch.shape(:sphere, t, v(tx + csz * 0.25_f32, th - 0.3_f32, tz - csz * 0.18_f32),
          v(csz * 0.72_f32, csz * 0.58_f32, csz * 0.72_f32), leaf_c2, ink: false)
      end

      if dice.chance?(0.75)
        px = dice.range(-w * 0.65_f32, w * 0.65_f32)
        build_palm_tree(batch, dice, t * Mat.identity.translate(px, 0_f32, dice.range(0.4, 2.4)))
      end

      # Mossy boulder + bright bougainvillea / hibiscus bush
      if dice.chance?(0.6)
        rx = dice.range(-w * 0.7_f32, w * 0.7_f32)
        batch.shape(:sphere, t, v(rx, 0.65_f32, 0.9_f32), v(dice.range(1.4, 2.6), dice.range(1.1, 1.8), dice.range(1.3, 2.2)), rock_c, ink: false)
      end
      if dice.chance?(0.5)
        fx = dice.range(-w * 0.7_f32, w * 0.7_f32)
        batch.shape(:sphere, t, v(fx, 0.85_f32, 0.6_f32), v(1.5_f32, 1.2_f32, 1.4_f32),
          Paint.toon(dice.pick([0xff4f8b, 0xff8a2a, 0xffe042]), Finish::Cloth, 1), ink: false)
      end
    end

    # Traditional Philippine bangka outrigger boat moored in the turquoise lagoon.
    def build_bangka_boat(batch : Batch, dice : Dice, t : Mat) : Nil
      hull = Paint.toon(dice.pick([0xf4f0e6, 0x1e88e5, 0xe53935, 0xffb300]), Finish::Paint, 2)
      trim = Paint.toon(dice.pick(BOARD_COLS), Finish::Paint, 1)
      bamboo = Paint.toon(0xb88c4a, Finish::Wood, 2)
      canopy = Paint.toon(dice.pick([0x1565c0, 0x2e7d32, 0xf4f4f0]), Finish::Cloth, 2)
      batch.box(v(-0.65, 0.0, -3.2), v(0.65, 0.65, 3.2), hull, transform: t, ink: false)
      batch.box(v(-0.68, 0.42, -3.1), v(0.68, 0.56, 3.1), trim, transform: t, ink: false)
      batch.shape(:wedge, t, v(0.0, 0.36, 4.1), v(1.2, 0.72, 1.85), hull, ALONG, ink: false)
      # Twin bamboo outriggers (katig)
      {-1.6_f32, 1.4_f32}.each do |oz|
        batch.box(v(-3.0, 0.45, oz - 0.06), v(3.0, 0.57, oz + 0.06), bamboo, transform: t, ink: false)
      end
      {-2.95_f32, 2.95_f32}.each do |ox|
        batch.box(v(ox - 0.09, 0.05, -2.8), v(ox + 0.09, 0.22, 2.8), bamboo, transform: t, ink: false)
      end
      # Sunshade canopy
      batch.box(v(-0.78, 1.72, -1.8), v(0.78, 1.82, 1.4), canopy, transform: t, ink: false)
      {-0.62_f32, 0.62_f32}.each do |px|
        {-1.6_f32, 1.2_f32}.each do |pz|
          batch.box(v(px - 0.04, 0.65, pz - 0.04), v(px + 0.04, 1.72, pz + 0.04), bamboo, transform: t, ink: false)
        end
      end
    end

    # Charming La Union / El Nido bamboo & nipa surf shack, dive shop, or beachfront cafe
    # (1-to-1 geometry match with Godot's build_coastal_building).
    # Returns {door_x, door_w, shop_name, height}.
    def build_coastal_shack(batch : Batch, dice : Dice, t : Mat, width : Float64,
                            walls : Array(Tuple(V, V, Mat)), signs : SignAtlas?) : Tuple(Float32, Float32, String, Float32)
      w = {width.to_f32 * 0.5_f32 - 0.2_f32, 4.0_f32}.min
      depth = dice.range(5.5, 7.2)
      bamboo = Paint.toon(dice.pick([0xc49a5a, 0xb28748, 0x9e733b]), Finish::Wood, 2)
      dark_wood = Paint.toon(0x6d4a2a, Finish::Wood, 3)
      thatch = Paint.toon(dice.pick([0xc8a464, 0xb8904e, 0xd4b270]), Finish::Cloth, 3)
      plaster = Paint.toon(dice.pick([0xf6efe0, 0xa8e0dc, 0xffe0a8, 0xffcbb8]), Finish::Plaster, 2)
      string_light = Paint.toon(0xffe99c, Finish::Glow, 1)
      wall_h = 3.1_f32

      # Elevated timber deck + open-air bamboo/plaster hut + collider
      batch.box(v(-w - 0.2_f32, 0, -0.8), v(w + 0.2_f32, 0.35, depth), dark_wood, transform: t, ink: true)
      batch.box(v(-w, 0.35, 0.2), v(w, wall_h, depth), dice.chance?(0.45) ? plaster : bamboo, transform: t, ink: true)
      walls << {v(-w, 0, 0.0), v(w, wall_h + 1.8_f32, depth), t}

      # 3 bamboo veranda posts & doorway
      door_x = dice.range(-w * 0.45_f32, w * 0.45_f32)
      door_w = 1.4_f32
      {-w + 0.12_f32, 0_f32, w - 0.12_f32}.each do |px|
        batch.shape(:cylinder, t, v(px, wall_h * 0.5_f32 + 0.2_f32, -0.65_f32), v(0.18, wall_h, 0.18), bamboo, ink: true)
      end
      batch.box(v(door_x - door_w * 0.5_f32, 0.35, 0.15), v(door_x + door_w * 0.5_f32, 2.55, 0.55),
        Paint.toon(0x201818, Finish::Plastic, 1), transform: t, ink: false)

      # Steep tropical pitched nipa/cogon thatched roof + bamboo ridge pole
      r_over = w + 0.75_f32
      r_front = -1.35_f32
      r_back = depth + 0.65_f32
      r_mid = (r_front + r_back) * 0.5_f32
      r_span = (r_back - r_front) * 0.5_f32
      front_t = t * Mat.identity.translate(0_f32, wall_h + 0.65_f32, r_mid - r_span * 0.42_f32) * Mat.identity.rotate_x(-0.44_f32)
      batch.box(v(-r_over, -0.14, -r_span * 0.58_f32), v(r_over, 0.14, r_span * 0.58_f32), thatch, transform: front_t, ink: true)
      back_t = t * Mat.identity.translate(0_f32, wall_h + 0.65_f32, r_mid + r_span * 0.42_f32) * Mat.identity.rotate_x(0.44_f32)
      batch.box(v(-r_over, -0.14, -r_span * 0.58_f32), v(r_over, 0.14, r_span * 0.58_f32), thatch, transform: back_t, ink: true)
      batch.shape(:cylinder, t, v(0, wall_h + 1.48_f32, r_mid), v(0.24, r_over * 2.05_f32, 0.24), bamboo, ACROSS, ink: true)

      # Warm glowing festival string lights along the eaves
      5.times do |k|
        lx = -w + 0.3_f32 + k * ((w * 2 - 0.6_f32) / 4_f32)
        batch.shape(:sphere, t, v(lx, wall_h - 0.18_f32, -0.78_f32), v(0.18, 0.18, 0.18), string_light, ink: false)
      end

      # Leaning colorful surfboards outside the shack
      2.times do |k|
        sx = door_x >= 0_f32 ? (-w + 0.55_f32 + k * 0.52_f32) : (w - 0.55_f32 - k * 0.52_f32)
        bc = Paint.toon(dice.pick(BOARD_COLS), Finish::Paint, 1)
        bq = Q.axis_angle(v(1, 0, 0), 0.18_f32) * Q.axis_angle(UP, dice.range(-0.2, 0.2))
        bt = t * Mat.identity.translate(sx, 1.25_f32, -0.42_f32) * bq.matrix
        batch.box(v(-0.22, -0.95, -0.04), v(0.22, 0.95, 0.04), bc, transform: bt, ink: true)
      end

      # Hand-painted driftwood signboard cleanly mounted in front of the roof eave
      name = dice.pick(COAST_SHOPS)
      bw = {w * 2 - 0.4_f32, 4.4_f32}.min
      board_mat = Paint.toon(dice.pick([0xffe066, 0x9ef0f0, 0xffffff, 0xffbe76]), Finish::Wood, 2)
      batch.box(v(-bw * 0.5_f32, wall_h + 0.15_f32, -1.15_f32), v(bw * 0.5_f32, wall_h + 0.78_f32, -0.98_f32),
        board_mat, transform: t, ink: true)
      if s_atlas = signs
        cx, cy, cz, _ = t.transform(0_f32, wall_h + 0.46_f32, -1.17_f32)
        rx, ry, rz, _ = t.transform(-1_f32, 0_f32, 0_f32, 0_f32)
        nx, ny, nz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
        s_atlas.quad(batch.builder(s_atlas.material), name, V.new(cx, cy, cz),
          V.new(rx, ry, rz).normalized, UP, V.new(nx, ny, nz).normalized, bw - 0.25_f32, 0.46_f32)
      end

      # Flanking palm tree beside the shack
      if dice.chance?(0.7)
        ps = dice.chance?(0.5) ? 1_f32 : -1_f32
        build_palm_tree(batch, dice, t * Mat.identity.translate(ps * (w + 0.8_f32), 0_f32, 1.2_f32), dice.range(7.5, 11.0))
      end

      {door_x, door_w, name, wall_h + 1.6_f32}
    end

    def coastal_prop(dice : Dice) : PropDesign
      r = dice.int(4)
      bp = Blueprint.new
      p = Parts.new
      case r
      when 0
        # Bamboo surfboard rack with 2 colourful boards
        p.box(v(0, 0.08, 0), v(1.30, 0.14, 0.55), BAMBOO, collide: true)
        {-0.55, 0.55}.each { |sx| p.cylinder(v(sx, 0.62, 0), v(0.08, 1.15, 0.08), BAMBOO) }
        p.box(v(-0.22, 1.05, 0.05), v(0.42, 1.85, 0.08), Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1), rotation: Q.axis_angle(v(1, 0, 0), -0.14_f32))
        p.box(v(0.24, 1.00, 0.05), v(0.40, 1.72, 0.08), Paint.toon(dice.pick(SURF_COLS), Finish::Paint, 1), rotation: Q.axis_angle(v(1, 0, 0), -0.10_f32))
        bp.add(:surfrack, p, V.new, density: 0.9)
        PropDesign.new(:coastal_surfrack, bp, v(0.7, 1.0, 0.4))
      when 1
        # Tropical beach umbrella + cooler
        p.cylinder(v(0, 1.15, 0), v(0.06, 2.30, 0.06), BAMBOO, collide: true)
        p.cylinder(v(0, 2.22, 0), v(2.15, 0.22, 2.15), Paint.toon(dice.pick(SURF_COLS), Finish::Cloth, 1))
        p.box(v(0.55, 0.26, 0.22), v(0.62, 0.48, 0.42), Paint.toon(0xff4d4d, Finish::Plastic, 1))
        bp.add(:umbrella, p, V.new, density: 0.8)
        PropDesign.new(:coastal_umbrella, bp, v(0.7, 1.2, 0.6))
      when 2
        # Buko coconut stand basket
        p.cylinder(v(0, 0.34, 0), v(0.78, 0.68, 0.78), BAMBOO, collide: true)
        4.times do |k|
          a = k * HALF_PI
          p.sphere(v(::Math.cos(a) * 0.18, 0.74, ::Math.sin(a) * 0.18), v(0.24, 0.24, 0.24), Paint.toon(0x4ea832, Finish::Cloth, 1))
        end
        bp.add(:buko, p, V.new, density: 1.0)
        PropDesign.new(:coastal_buko, bp, v(0.45, 0.5, 0.45))
      else
        # Beach kayak resting on sawhorses
        p.box(v(0, 0.56, 0), v(0.72, 0.32, 2.65), Paint.toon(dice.pick(SURF_COLS), Finish::Plastic, 1), collide: true)
        p.box(v(0, 0.70, 0), v(0.48, 0.10, 0.95), DARK, ink: false)
        {-0.85, 0.85}.each { |sz| p.box(v(0, 0.22, sz), v(0.76, 0.42, 0.12), BAMBOO) }
        bp.add(:kayak, p, V.new, density: 0.85)
        PropDesign.new(:coastal_kayak, bp, v(0.45, 0.4, 1.35))
      end
    end
  end
end
