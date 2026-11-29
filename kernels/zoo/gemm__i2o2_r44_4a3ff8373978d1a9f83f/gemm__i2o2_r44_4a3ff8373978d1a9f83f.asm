{% macro dot(label) %}
{% if k > 1 %}
# Multiply the buffered input while loading the next channel into the same slot.
{{ label }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.tail_bound }} {{ label }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR3 1 ;;
    SET LR10 {{ cr.widths }} ; DEC LR14 1 ;;
width:
    SET LR4 LR14 ; SET LR9 {{ cr.n }} ;;
channel:
# Each output channel has a bias row followed by the high and low weight rows.
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR5 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR6 LR14 ;;
{{ dot('dot_hi') }}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR6 1 ; INC LR4 1 ; SET LR5 LR1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR6 LR14 ;;
{{ dot('dot_lo') }}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 channel ;;
    ADD LR1 LR1 {{ cr.instride }} ; DEC LR10 1 ;;
    BNE LR10 CR0 width ;;
    HALT ;;
