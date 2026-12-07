module Leaderboards
  module Ordering
    class Streaks
      def initialize(base_ordering: Points.new)
        @base_ordering = base_ordering
      end

      def key(row)
        [ -row.current_streak, *@base_ordering.key(row) ]
      end
    end
  end
end
