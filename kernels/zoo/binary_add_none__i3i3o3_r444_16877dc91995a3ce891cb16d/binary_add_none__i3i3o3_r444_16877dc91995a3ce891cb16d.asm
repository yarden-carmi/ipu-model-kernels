{% set pack = 128 // out0_d3 %}
{% set items = out0_d0 * out0_d2 %}
{% set uniform = items <= pack or items % pack == 0 %}
{% if uniform %}
{% set mask = (cr.tail_mask if items <= pack else cr.full_mask) ~ '.L' %}
{% macro row(ahead) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR6 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {% if ahead %}INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.loop_limit }} loop ;{% else %}HALT ;{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d1 * ((items + pack - 1) // pack) > 1 %}
loop:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR2 128 ; SET LR3 {{ cr.row_group }} ;;
loop:
    DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ row(cr.full_mask ~ '.L') }}
    B loop ;;
tail:
    {{ row(cr.tail_mask ~ '.L') }}
    SET LR3 {{ cr.row_group }} ; BLT.S LR4 {{ cr.last_row }} loop ;;
    HALT ;;
{% endif %}
