module Admin
  # Presentación de la pantalla de Puntajes: cada tipo de críptico pertenece a una
  # familia (con su color) y lleva una descripción corta y un ejemplo del enunciado,
  # para reconocerlo de un vistazo sin depender solo del nombre.
  module ScoringHelper
    TYPE_FAMILIES = {
      "reorder" => { label: "Reordenar letras", types: %w[anagrama inversion] },
      "pick" => { label: "Tomar letras", types: %w[oculta iniciales finales] },
      "change" => { label: "Quitar o cambiar", types: %w[supresion sustitucion] },
      "pieces" => { label: "Unir piezas", types: %w[charada contenedor simbolos] },
      "sense" => { label: "Sonido y sentido", types: %w[homofono doble_definicion] },
      "combined" => { label: "Varias operaciones", types: %w[combinada] }
    }.freeze

    TYPE_DETAILS = {
      "anagrama" => { summary: "Reordena las letras del material", example: "AMOR → MORA" },
      "inversion" => { summary: "El material se lee al revés", example: "RAMA → AMAR" },
      "oculta" => { summary: "La respuesta está escrita de corrido", example: "caMA TEjida → MATE" },
      "iniciales" => { summary: "Primeras letras de palabras seguidas", example: "Ocho Sapos Observan → OSO" },
      "finales" => { summary: "Últimas letras de palabras seguidas", example: "tíO gaS añO → OSO" },
      "supresion" => { summary: "Se quita una letra", example: "(F)RÍO → RÍO" },
      "sustitucion" => { summary: "Se cambia una letra por otra", example: "PELO → VELO" },
      "charada" => { summary: "Piezas pegadas una detrás de otra", example: "GIRA + SOL" },
      "contenedor" => { summary: "Una pieza va dentro de otra", example: "CA(MI)SA" },
      "simbolos" => { summary: "Abreviaturas y símbolos convencionales", example: "Ca + Fe → CAFE" },
      "homofono" => { summary: "Suena igual que otra palabra", example: "CAZA ≈ CASA" },
      "doble_definicion" => { summary: "Dos definiciones de la misma palabra", example: "felino = herramienta: GATO" },
      "combinada" => { summary: "Dos o más operaciones juntas", example: "MANCO revuelto + I → CAMINO" }
    }.freeze

    FAMILY_BY_TYPE = TYPE_FAMILIES.each_with_object({}) do |(family, config), by_type|
      config[:types].each { |type| by_type[type] = family }
    end.freeze

    # Las reglas de puntos agrupadas por familia, en el orden de TYPE_FAMILIES.
    def type_scores_by_family(type_scores)
      by_type = type_scores.index_by(&:puzzle_type)
      TYPE_FAMILIES.keys.flat_map { |family| TYPE_FAMILIES[family][:types].map { |type| by_type.fetch(type) } }
    end

    def type_family(puzzle_type)
      FAMILY_BY_TYPE.fetch(puzzle_type)
    end

    def type_family_label(puzzle_type)
      TYPE_FAMILIES.fetch(type_family(puzzle_type))[:label]
    end

    def type_detail(puzzle_type)
      TYPE_DETAILS.fetch(puzzle_type)
    end

    # Puntos del tipo × multiplicador, como en el enunciado. Con un valor inválido no hay base.
    def scoring_base(points, multiplier)
      return Admin::DisplayHelper::EMPTY_VALUE unless points.is_a?(Numeric) && multiplier.is_a?(Numeric)

      admin_number(points * multiplier, precision: 2)
    end
  end
end
