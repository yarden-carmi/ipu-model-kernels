{# Gather one output row from the writer's packed rows. #}
{% macro gather(n, label, ds) %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR4 1 ; DEC LR3 1 ;;
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR6 {{label}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
pixel:
    SET LR6 CR0 ;;
    {% if in0_d1 == 1 %}DEC LR6 1{% else %}INC LR6 {{ [in0_d1,128]|min - 2 }}{% endif %} ;;
    {{ gather([in0_d1,128]|min, 'first', cr.tail_ds if in0_d1 <= 128 else cr.full_ds) }}
{% if in0_d1 > 128 %}
    INC LR1 1 ; SET LR6 CR0 ;;
    {% if in0_d1 == 129 %}DEC LR6 1{% else %}INC LR6 {{ in0_d1 - 130 }}{% endif %} ;;
    {{ gather(in0_d1 - 128, 'second', cr.tail_ds) }}
    DEC LR1 1 ;;
{% endif %}
    ADD LR1 LR1 {{cr.input_pitch}} ; INC LR7 1 ; BLT.S LR7 {{cr.last_pixel}} pixel ;;
    HALT ;;
