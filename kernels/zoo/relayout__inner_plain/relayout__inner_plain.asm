{# Both layouts are identical; stream their rows. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
row_loop:
{% if in0_d2 <= 128 %}
    {{ copy(cr.tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% else %}
{% if in0_d2 // 128 > 32 %}
    SET LR3 CR0 ;;
full_loop:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_last ~ ' full_loop') }}
{% else %}
{% for i in range(in0_d2 // 128) %}
{% if loop.last and in0_d2 % 128 == 0 %}
    {{ copy(cr.active, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% else %}
    {{ copy(cr.active) }}
{% endif %}
{% endfor %}
{% endif %}
{% if in0_d2 % 128 %}
    {{ copy(cr.tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% elif in0_d2 // 128 > 32 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_limit }} row_loop ;;
{% endif %}
{% endif %}
    HALT ;;
