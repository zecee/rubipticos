module Leaderboards
  module Ordering
    class Points
      def key(row)
        [ -row.points, row.average_seconds.nil? ? 1 : 0, row.average_seconds || 0, row.player_id ]
      end
    end
  end
end
