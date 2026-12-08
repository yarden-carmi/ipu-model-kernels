{% macro add_row(mask, advance=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if advance %}; INC LR4 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR5 CR0 ;;
plane:
    SET LR3 CR0 ; SET LR6 LR5 ;;
line:
    SET LR4 LR6 ; SET LR7 CR0 ;;
{% if width_rows <= 32 %}
{% for i in range(width_rows) %}
    {{ add_row(cr.tail if i == width_rows - 1 else 'CR15', i > 0) }}
{% endfor %}
{% else %}
{% if out0_d2 > 128 %}
chunk:
    {{ add_row('CR15') }}
    INC LR7 1 ; INC LR4 1 ;;
    BLT.S LR7 {{ cr.full_rows }} chunk ;;
{% endif %}
    {{ add_row(cr.tail) }}
{% endif %}
    ADD LR6 LR6 {{ cr.output_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d1 }} line ;;
    ADD LR5 LR5 {{ cr.width_rows }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d0 }} plane ;;
    HALT ;;
