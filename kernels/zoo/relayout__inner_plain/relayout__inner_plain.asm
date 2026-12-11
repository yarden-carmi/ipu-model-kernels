{# The two handed layouts coincide: copy each padded width row in place. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
row_loop:
{% if in0_d3 <= 128 %}
    {{ copy(cr.width_tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.copy_plane_limit ~ ' row_loop') }}
{% else %}
{% if in0_d3 // 128 > 32 %}
    SET LR3 CR0 ;;
full_loop:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_last ~ ' full_loop') }}
{% else %}
{% for i in range(in0_d3 // 128) %}
    {{ copy(cr.active) }}
{% endfor %}
{% endif %}
{% if in0_d3 % 128 %}
    {{ copy(cr.width_tail) }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.copy_plane_limit }} row_loop ;;
{% endif %}
    HALT ;;
