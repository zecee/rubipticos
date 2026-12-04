module Admin
  # Marcado de errores de validación por campo en los formularios del backend.
  module FormHelper
    def admin_field_class(record, attribute)
      class_names("admin-field", "admin-field--invalid" => record.errors.include?(attribute))
    end

    # Primer error del campo, enlazado al input con aria-describedby.
    def admin_field_error(record, attribute)
      message = record.errors.full_messages_for(attribute).first
      return unless message

      tag.p(message, id: "#{attribute}-error", class: "admin-field__error")
    end

    def admin_input_aria(record, attribute, describedby: nil)
      invalid = record.errors.include?(attribute)
      ids = [ describedby, ("#{attribute}-error" if invalid) ].compact.join(" ")
      { invalid: (true if invalid), describedby: ids.presence }
    end
  end
end
