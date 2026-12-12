{# Broadcast each input scalar onto output-channel lanes. #}
{% macro step(distance, label) %}
{% if distance // 128 %} INC LR2 {{ distance // 128 }} ;; {% endif %}
{% if distance % 128 %}
    INC LR3 {{ distance % 128 }} ;;
    BLT.S LR3 {{ cr.width }} {{ label }} ;;
    INC LR2 1 ; SUB LR3 LR3 {{ cr.width }} ;;
{{ label }}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
{% if k % 128 == 0 %}
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 {{ cr.last_lane }} lane ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    BNE LR9 CR0 chunk ;;
{% else %}
    SET LR2 LR8 ; SET LR3 LR11 ; SET LR9 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
scalar:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ;;
    BEQ LR9 CR0 end_scalar ;;
    {{ step(1, 'carry') }}
    B scalar ;;
{% endif %}
end_scalar:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR2 LR8 ; SET LR3 LR11 ;;
    {{ step(k, 'row_carry') }}
    SET LR8 LR2 ; SET LR11 LR3 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.sixteen }} next_row ;;
    SET LR14 CR0 ;;
{% if (16*k) % 128 %}
    BEQ LR11 CR0 next_row ; INC LR8 1 ; SET LR11 CR0 ;;
{% endif %}
next_row:
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
