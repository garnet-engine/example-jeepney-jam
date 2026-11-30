module JeepneyJam
  module Characters
    # A saved person: fixed body-slider, face-field and skin values for the
    # people model (in `people.json`'s own units: stature in metres, the rest
    # as its fields and sliders run; skin as skin.cr maps it) plus an outfit. Fields left out sit at the
    # population mean, and values are clamped to each field's range. Built
    # through the same morphing path as sampled locals (morphs.cr); only the
    # values are fixed instead of drawn from the look's hash.
    record Profile, female : Bool, pieces : Array(String), values : Hash(String, Float32),
      shirt2 : Int32 = 0xffffff, props : String? = nil do
      # This profile with some values replaced (and others kept).
      def with(values : Hash(String, Float32)) : Profile
        copy_with(values: @values.merge(values))
      end

      # This profile wearing different pieces.
      def wearing(pieces : Array(String)) : Profile
        copy_with(pieces: pieces)
      end

      # A stable text form of the values, for cache keys.
      def key : String
        @values.keys.sort.map { |k| "#{k}=#{@values[k].round(4)}" }.join(',')
      end
    end

    # The special roles. `props` names the baked model their props are
    # borrowed from where the people model has none (backpack, hammock, pink
    # umbrella, handbag); their bodies and clothes are all the people model's.
    module Profiles
      # The driver: a heavy-ish frame with a modest beer belly, broad face,
      # heavy lids and a soft double chin; rolled-up tee, shorts, slippers,
      # towel round the neck and a cap.
      DRIVER = Profile.new(false, %w(hair_buzz top_rolled bottom_shorts feet_slippers hand_l hand_r acc_towel hat_cap),
        {"skin_tone" => 0.68_f32, "skin_undertone" => 0.3_f32,
         "stature" => 1.66_f32, "weight" => 0.75_f32, "muscle" => 0.25_f32, "shoulders" => 0.4_f32, "belly" => 0.25_f32,
         "neck" => 0.4_f32, "posture" => 0.3_f32, "age" => 0.5_f32,
         "face_wide" => 1.03_f32, "jaw" => 1.1_f32, "cheeks" => 1.17_f32, "cheek_full" => 1.25_f32, "nose" => 1.12_f32,
         "nose_wide" => 1.08_f32, "brow" => 1.12_f32, "lids" => 0.42_f32, "double_chin" => 0.45_f32,
         "lip_low" => 1.1_f32, "ear_out" => 1.1_f32})

      # The driver asleep at the finish: the same man, cap over his face and
      # his shirt rolled up to the chest over the belly ("Pinoy aircon").
      # `top_shirtup` falls back to `top_rolled` until the people model has it.
      DRIVER_NAPPING = DRIVER.wearing(DRIVER.pieces.map do |p|
        case p
        when "hat_cap"    then "hat_face_cap"
        when "top_rolled" then "top_shirtup"
        else                   p
        end
      end)

      # The husband: tall and heavy with a big belly his frame carries, bald,
      # big-nosed and sunburnt; floral shirt, cargo shorts, socks and sandals.
      HUSBAND = Profile.new(false, %w(hair_bald top_floral bottom_cargo feet_socks_sandals hand_l hand_r),
        {"skin_tone" => 0.06_f32, "skin_undertone" => -0.85_f32,
         "stature" => 1.79_f32, "weight" => 1.35_f32, "muscle" => -0.1_f32, "shoulders" => 0.7_f32, "arms" => 0.3_f32,
         "legs" => 0.4_f32, "hips" => 0.3_f32, "belly" => 0.85_f32, "neck" => 0.5_f32, "posture" => 0.35_f32, "age" => 0.55_f32,
         "jaw" => 1.12_f32, "nose" => 1.17_f32, "nose_len" => 1.06_f32, "nose_bridge" => 1.1_f32, "cheeks" => 1.18_f32,
         "double_chin" => 0.65_f32, "ears" => 1.12_f32, "brow" => 1.2_f32, "face_long" => 1.03_f32, "lids" => 0.3_f32,
         "eye" => 0.93_f32, "crease" => 0.35_f32, "skull_long" => 1.03_f32})

      # The wife: petite, full lips and cheeks, big tilted eyes, fine brows;
      # styled hair, blouse, jeans, earrings, pink umbrella and handbag.
      WIFE = Profile.new(true, %w(hair_styled top_blouse bottom_jeans feet_slippers hand_l hand_r_grip prop_umbrella_pink
        prop_handbag acc_earrings),
        {"skin_tone" => 0.48_f32, "skin_undertone" => 0.15_f32,
         "stature" => 1.5_f32, "weight" => 0.0_f32, "muscle" => -0.3_f32, "bust" => 1.1_f32, "hips" => 0.25_f32,
         "belly" => -0.3_f32, "glutes" => 0.3_f32, "posture" => 0.05_f32, "age" => 0.4_f32,
         "lip_up" => 1.25_f32, "lip_low" => 1.3_f32, "mouth_wide" => 1.03_f32, "cheeks" => 1.14_f32,
         "cheek_full" => 1.25_f32, "brow" => 0.8_f32, "eye" => 1.14_f32, "eye_tilt" => 0.45_f32, "nose" => 0.92_f32,
         "nose_wide" => 1.05_f32, "jaw" => 0.95_f32, "chin" => 0.92_f32},
        props: "female_slim")

      # The backpacker: tall and lanky, long face and big straight nose;
      # messy hair, linen top, elephant pants, bracelets, phone and backpack.
      BACKPACKER = Profile.new(false, %w(hair_messy top_linen bottom_elephant feet_slippers hand_l hand_r_grip prop_phone
        prop_backpack acc_bracelets),
        {"skin_tone" => 0.1_f32, "skin_undertone" => -0.25_f32,
         "stature" => 1.76_f32, "weight" => -0.65_f32, "muscle" => -0.25_f32, "shoulders" => -0.2_f32,
         "belly" => -0.6_f32, "neck" => -0.3_f32, "posture" => 0.1_f32, "age" => 0.15_f32,
         "nose" => 1.18_f32, "nose_len" => 1.08_f32, "nose_bridge" => 1.15_f32, "jaw" => 1.05_f32, "face_long" => 1.04_f32,
         "cheeks" => 0.9_f32, "cheek_full" => 0.75_f32, "lids" => 0.12_f32, "chin" => 1.08_f32, "chin_out" => 0.3_f32,
         "eye_gap" => 1.04_f32, "skull_long" => 1.03_f32},
        props: "male_slim")

      # The free spirit: slight, narrow-jawed, upturned nose and wide tilted
      # eyes; dreads, layers, long skirt, hammock, crossbody bag, bracelets.
      FREE_SPIRIT = Profile.new(true, %w(hair_dreads top_layers bottom_long_skirt feet_slippers hand_l hand_r prop_hammock
        acc_crossbody acc_bracelets),
        {"skin_tone" => 0.04_f32, "skin_undertone" => -0.1_f32,
         "stature" => 1.55_f32, "weight" => -0.4_f32, "muscle" => -0.2_f32, "bust" => 0.85_f32, "belly" => -0.4_f32,
         "posture" => 0.05_f32, "age" => 0.25_f32,
         "nose" => 1.08_f32, "nose_tip" => 1.15_f32, "face_long" => 1.03_f32, "cheeks" => 0.92_f32, "cheek_full" => 0.9_f32,
         "jaw" => 0.93_f32, "lids" => 0.12_f32, "eye" => 1.1_f32, "eye_tilt" => 0.6_f32, "lip_low" => 1.2_f32,
         "mouth_wide" => 1.04_f32},
        shirt2: 0xb89a6a, props: "female_slim")

      # The veteran: thickset and still strong, square jaw and heavy brow,
      # weathered; high-and-tight, polo, cargo, boots, unit cap, aviators, cigar.
      VETERAN = Profile.new(false, %w(hair_high_tight top_polo bottom_cargo feet_boots hand_l hand_r hat_unit_cap
        acc_aviators acc_cigar),
        {"skin_tone" => 0.13_f32, "skin_undertone" => -0.55_f32,
         "stature" => 1.71_f32, "weight" => 0.7_f32, "muscle" => 0.9_f32, "shoulders" => 0.7_f32, "arms" => 0.4_f32,
         "belly" => 0.2_f32, "neck" => 0.65_f32, "posture" => 0.0_f32, "age" => 0.75_f32,
         "jaw" => 1.13_f32, "jaw_angle" => 1.4_f32, "chin" => 1.12_f32, "chin_wide" => 1.14_f32, "chin_out" => 0.5_f32,
         "brow" => 1.3_f32, "brow_y" => -0.4_f32, "nose" => 1.15_f32, "nose_bridge" => 1.1_f32, "cheeks" => 0.92_f32,
         "cheek_full" => 0.8_f32, "face_long" => 1.03_f32, "double_chin" => 0.2_f32, "ears" => 1.08_f32,
         "crease" => 0.6_f32, "lids" => 0.3_f32, "mouth_wide" => 0.96_f32, "lip_up" => 0.8_f32})

      # The profile a role is built from, or nil for a sampled local.
      def self.for(role : Role) : Profile?
        case role
        when .driver?      then DRIVER
        when .husband?     then HUSBAND
        when .wife?        then WIFE
        when .backpacker?  then BACKPACKER
        when .free_spirit? then FREE_SPIRIT
        when .veteran?     then VETERAN
        end
      end
    end
  end
end
