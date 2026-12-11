{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% set fast = s0_k % in0_d3 == 0 and in0_d3 in [32, 64] %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR7 {{ cr.s0_k }} ;;
chunk:
{% if fast %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% macro fastmac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if i == in0_d3 - 3 %}; SUB LR7 LR7 LR14{% elif i == in0_d3 - 2 %}; INC LR2 1{% elif i == in0_d3 - 1 %}; BNE LR7 CR0 chunk{% endif %} ;;
{% endmacro %}
{% for i in range(in0_d3 // 2) %}{{ fastmac(i * 2) }}{{ fastmac(i * 2 + 1) }}{% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ; DEC LR7 1 ; BEQ LR3 {{ cr.last_lane }} advance ;;
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B finish ;;
advance:
    INC LR2 1 ; SET LR3 CR0 ; BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR8 LR2 ; SET LR11 LR3 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
