{% set pack = [1, 128 // out0_d3] | max %}
{% set nrows = (out0_d2 + pack - 1) // pack %}
{% macro row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
channel_loop:
{% for i in range(nrows) %}
    {{ row(cr.tail_mask if i == nrows - 1 else cr.full_mask) }}
{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.channels }} channel_loop ;;
    HALT ;;
