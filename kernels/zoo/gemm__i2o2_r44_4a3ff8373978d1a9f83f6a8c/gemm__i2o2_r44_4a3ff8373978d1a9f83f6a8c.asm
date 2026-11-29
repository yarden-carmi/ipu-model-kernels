{% if k <= 128 and in0_d2 <= 128 %}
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
{% else %}
# Walk each height tile and stream weight rows in chunks of 128 channels.
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.widths }} ; DEC LR5 1 ;;
width:
    SET LR9 {{ cr.n }} ; SET LR4 CR0 ;;
channel:
    SET LR11 {{ cr.htiles }} ; SET LR12 LR8 ;;
height:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR12 ; SET LR3 LR4 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.htiles }} ;;
weight_chunk:
    INC LR3 1 ; SET LR6 CR0 ; SET LR1 CR0 ;;
    INC LR6 128 ; DEC LR1 1 ;;
    LD.MULT R0 LR3 {{ cr.w }} ;;
mac:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.htiles }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; DEC LR7 1 ; DEC LR6 1 ; BEQ LR7 CR1 finish_mac ;;
    BNE LR6 CR0 mac ;;
    B weight_chunk ;;
finish_mac:
    DEC LR11 1 ; BEQ LR11 CR1 last_height ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; B height ;;
last_height:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR4 LR4 {{ cr.wstride }} ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    ADD LR8 LR8 {{ cr.instride }} ; DEC LR10 1 ; BNE LR10 CR1 width ;;
    HALT ;;
{% endif %}
