{#
  Element gather: in0 is read in its stored (pack d1) order. For output row (d1, c), lane j takes
  raw element q = d1 + S*(128c + j): row q // 128, lane q % 128. Each step adds S: the row by sq (+1 on a
  lane carry) and the lane by sr (-128 on a carry). The carry is a branch on the lane before the step.
  Output rows are (d1, c) in order: row 3*d1 + c, so no padding.
#}
{% macro gather(lane='LR2') %}
    MULT.EE {{ lane }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;
{% endmacro %}
{% macro finish_group(c, carry) %}
    {{ gather('LR10') }} INC LR3 32 ; ADD LR1 LR1 {{ cr.carry_steps ~ '.L' if carry else cr.sq }} ; ADD LR2 LR2 {{ cr.carry_steps ~ '.H' if carry else cr.sr }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR9 G{{ c }} ;;
{% endmacro %}
{% macro row(c) %}
    SET LR1 {% if c == 0 %}LR5{% elif c == 1 %}LR13{% else %}LR14{% endif %} ; SET LR2 LR6 ; SET LR3 {% if in0_d1 % 4 == 0 %}LR9{% else %}CR0{% endif %} ; LD.MULT R0 LR1 {{ cr.in0 }} {% if in0_d1 % 4 != 0 %}; B M{{ c }}{% endif %} ;;
{% if in0_d1 % 4 == 0 %}
G{{ c }}:
    {# Visit j, j+32, j+64, j+96. All four use the same source lane. #}
    {{ gather() }} INC.MODP2 LR3 LR15 7 ; ADD LR12 LR1 {{ cr.group_step }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ gather() }} INC LR3 32 ; ADD LR12 LR12 {{ cr.group_step }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ gather() }} INC LR3 32 ; ADD LR12 LR12 {{ cr.group_step }} ; SET LR10 LR2 ; LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR2 LR7 Gnocarry{{ c }} ;;
    {{ finish_group(c, true) }}
    B Gdone{{ c }} ;;
Gnocarry{{ c }}:
    {{ finish_group(c, false) }}
Gdone{{ c }}:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% else %}
Ua{{ c }}:
    ADD LR2 LR2 {{ cr.sr }} ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BGE.S LR3 LR9 Mlast{{ c }} ;;
M{{ c }}:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.sq }} ; BLT.S LR2 LR7 Ua{{ c }} ;;
Ub{{ c }}:
    INC LR1 1 ; SUB LR2 LR2 LR7 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR9 M{{ c }} ;;
Mlast{{ c }}:
    {{ gather() }} LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.last_lane }} ;;
    INC LR7 1 ;;
    SUB LR7 LR7 {{ cr.sr }} ; SET LR8 CR0 ;;
    INC LR9 {% if in0_d1 % 4 == 0 %}95 ; INC LR15 33{% else %}126{% endif %} ;;
    SET LR11 {{ cr.S }} ; SET LR13 {{ cr.S }} ;;
    DEC LR11 1 ; SET LR14 {{ cr.S }} ;;
    ADD LR14 LR14 {{ cr.S }} ;;
d1_loop:
{% for c in range(out0_d2 // 128) %}
    {{ row(c) }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.last_lane }} d1_next ;;
    SET LR6 CR0 ; INC LR5 1 ; INC LR13 1 ;;
    INC LR14 1 ;;
d1_next:
    INC LR8 1 ; BLT.S LR8 LR11 d1_loop ;;
    HALT ;;
