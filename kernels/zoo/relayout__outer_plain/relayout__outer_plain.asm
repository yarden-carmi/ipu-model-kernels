{# Stream identical channel-lane layouts, masking each pixel's final chunk. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
{% if in0_d0 * in0_d2 * in0_d3 == 1 and in0_d1 <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
{% else %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
pixel:
{% set full = (in0_d1 - 1) // 128 %}
{% if full > 32 %}
    SET LR3 CR0 ;;
chunks:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.r4_final_full ~ ' chunks') }}
{% else %}
{% for i in range(full) %}
    {{ copy(cr.active) }}
{% endfor %}
{% endif %}
    {{ copy(cr.width_tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.r4_planes ~ ' pixel') }}
{% endif %}
    HALT ;;
