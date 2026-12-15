{% macro row(label, ds) %}
    SET LR4 LR15 ; SET LR2 LR11 ; SET LR9 LR14 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    ADD LR2 LR2 {{ cr.plane }} ;;
{{ label }}_k:
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR9 1 ; BNE LR9 CR1 {{ label }}_next ;;
    B {{ label }}_end ;;
{{ label }}_next:
    ADD LR2 LR2 {{ cr.plane }} ; B {{ label }}_k ;;
{{ label }}_end:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 {{ cr.channel_last }} ; DEC LR5 1 ;;
channel:
    SET LR11 CR0 ; SET LR7 {{ cr.plane }} ;;
{% if (out0_d2 * out0_d3) % 128 %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 tail ;;
{% endif %}
rows:
    {{ row('full', cr.full) }}
    DEC LR7 1 ; BNE LR7 CR1 rows ;;
{% if (out0_d2 * out0_d3) % 128 %}
tail:
    {{ row('partial', cr.tail_ds) }}
{% endif %}
    ADD LR15 LR15 {{ cr.coeff_step }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
