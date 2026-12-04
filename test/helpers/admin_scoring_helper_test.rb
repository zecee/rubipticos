require "test_helper"

class AdminScoringHelperTest < ActionView::TestCase
  include Admin::DisplayHelper
  include Admin::ScoringHelper

  test "every puzzle type belongs to exactly one family and has a description" do
    family_types = Admin::ScoringHelper::TYPE_FAMILIES.values.flat_map { |config| config[:types] }

    assert_equal Cryptic::PUZZLE_TYPES.sort, family_types.sort
    assert_equal family_types.uniq, family_types
    assert_equal Cryptic::PUZZLE_TYPES.sort, Admin::ScoringHelper::TYPE_DETAILS.keys.sort
  end

  test "type_scores_by_family keeps every rule, grouped by family" do
    ordered = type_scores_by_family(PuzzleTypeScore.for_all_types)

    assert_equal Cryptic::PUZZLE_TYPES.size, ordered.size
    assert_equal %w[anagrama inversion oculta], ordered.first(3).map(&:puzzle_type)
    assert_equal "combinada", ordered.last.puzzle_type
  end

  test "type family label" do
    assert_equal "Reordenar letras", type_family_label("anagrama")
    assert_equal "Unir piezas", type_family_label("contenedor")
  end

  test "scoring_base multiplies points by the multiplier and has no value when one is missing" do
    assert_equal "300", scoring_base(100, 3)
    assert_equal "1.500", scoring_base(1000, BigDecimal("1.5"))
    assert_equal "125,5", scoring_base(251, BigDecimal("0.5"))
    assert_equal "—", scoring_base(nil, 2)
    assert_equal "—", scoring_base(100, nil)
  end
end
