require "../lineup"
include JeepneyJam
def sample : Blueprint
  bp = Blueprint.new
  p = Parts.new
  p.box(JeepneyJam.v(0, 0.5, 0), JeepneyJam.v(1, 1, 1), Paint.toon(0xff4060, Finish::Paint, 2))
  bp.add(:root, p)
  q = Parts.new
  q.sphere(JeepneyJam.v(0, 0.3, 0), JeepneyJam.v(0.6, 0.6, 0.6), Paint.toon(0x40a0ff, Finish::Plastic, 1))
  bp.add(:top, q, JeepneyJam.v(0, 1, 0), parent: 0, attach: Attach::Ball)
  bp
end
Lineup.run("/tmp/jj-lineup", [{"a", sample}, {"b", sample}])
