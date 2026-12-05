{#
  Element gather: in0 is read in its stored (pack d1) order. For output row (d1, c), lane j takes
  raw element q = d1 + S*(128c + j): row q // 128, lane q % 128. Each step adds S: the row by sq (+1 on a
  lane carry) and the lane by sr (-128 on a carry). The carry is a branch on the lane before the step.
  Output rows are (d1, c) in order: row 3*d1 + c, so no padding.
#}
{% macro row(c) %}
    SET LR1 {% if c == 0 %}LR5{% elif c == 1 %}LR13{% else %}LR14{% endif %} ; SET LR2 LR6 ; SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; B M{{ c }} ;;
Ua{{ c }}:
    ADD LR2 LR2 {{ cr.sr }} ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BGE.S LR3 LR9 Mlast{{ c }} ;;
M{{ c }}:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.sq }} ; BLT.S LR2 LR7 Ua{{ c }} ;;
Ub{{ c }}:
    INC LR1 1 ; SUB LR2 LR2 LR7 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR9 M{{ c }} ;;
Mlast{{ c }}:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.lane }} ;;
    SUB LR7 LR7 {{ cr.sr }} ; SET LR8 CR0 ;;
    INC LR9 126 ;;
    SET LR10 {{ cr.lane }} ; SET LR11 {{ cr.S }} ; SET LR13 {{ cr.S }} ;;
    DEC LR10 1 ; DEC LR11 1 ; SET LR14 {{ cr.S }} ;;
    ADD LR14 LR14 {{ cr.S }} ;;
d1_loop:
{% for c in range(out0_d2 // 128) %}
    {{ row(c) }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 LR10 d1_next ;;
    SET LR6 CR0 ; INC LR5 1 ; INC LR13 1 ;;
    INC LR14 1 ;;
d1_next:
    INC LR8 1 ; BLT.S LR8 LR11 d1_loop ;;
    HALT ;;
