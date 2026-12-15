{# Two adjacent spatial positions are packed into each input row group. #}
{% macro pixel(slot, tag) %}
    SET LR6 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{{ tag }}_tile:
    SET LR2 LR8 ; SET LR3 CR0 ; SET LR9 LR14 ;;
    INC LR2 {{ (slot * in0_d1) // 128 }} ; INC LR3 {{ (slot * in0_d1) % 128 }} ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
{{ tag }}_k:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ; DEC LR9 1 ; BEQ LR9 CR1 {{ tag }}_final ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    BLT.S LR3 {{ cr.width }} {{ tag }}_k ;;
    SET LR3 CR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR3 1 ; B {{ tag }}_k ;;
{{ tag }}_final:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ tag }}_end:
    DEC LR6 1 ; BEQ LR6 CR1 {{ tag }}_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B {{ tag }}_tile ;;
{{ tag }}_last:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR11 {{ cr.pairs }} ;;
pair:
    {{ pixel(0, 'first') }}
{% if in0_d3 % 2 %}
    DEC LR11 1 ; BEQ LR11 CR1 end_pair ;;
    {{ pixel(1, 'second') }}
    ADD LR8 LR8 {{ cr.group }} ; B pair ;;
end_pair:
    ADD LR8 LR8 {{ cr.group }} ;;
{% else %}
    {{ pixel(1, 'second') }}
    ADD LR8 LR8 {{ cr.group }} ; DEC LR11 1 ; BNE LR11 CR1 pair ;;
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
