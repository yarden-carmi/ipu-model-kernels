{% set full = cr.full ~ '.L' %}
{% macro tap(dy,dx) %}
    SET LR8 LR4 ; SET LR9 LR3 ;;
    {% if dy < 0 %} DEC LR8 {{ -dy }} ;; {% elif dy > 0 %} INC LR8 {{ dy }} ;; {% endif %}
    {% if dx < 0 %} DEC LR9 {{ -dx }} ;; {% elif dx > 0 %} INC LR9 {{ dx }} ;; {% endif %}
    BLT.S LR8 CR0 skip_{{dy+1}}_{{dx+1}} ;;
    BGE.S LR8 {{ cr.in0_d2 }} skip_{{dy+1}}_{{dx+1}} ;;
    BLT.S LR9 CR0 skip_{{dy+1}}_{{dx+1}} ;;
    BGE.S LR9 {{ cr.in0_d3 }} skip_{{dy+1}}_{{dx+1}} ;;
    SET LR10 LR5 ;;
{% if dy < 0 %}    DEC LR10 {{ in0_d3 }} ;; {% elif dy > 0 %}    INC LR10 {{ in0_d3 }} ;; {% endif %}
    ADD LR10 LR10 LR9 ;;
{% if cin > 128 %}    ADD LR10 LR10 LR10 ;;{% endif %}
{% for k in range((cin+127)//128) %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR15 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ full }} ; INC LR10 1 ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ full }} ; INC LR7 1 ;;
{% endfor %}
    B end_{{dy+1}}_{{dx+1}} ;;
skip_{{dy+1}}_{{dx+1}}:
    INC LR7 {{ 2*((cin+127)//128) }} ;;
end_{{dy+1}}_{{dx+1}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR6 CR0 ;;
xloop:
    SET LR1 CR0 ;;
cloop:
    SET LR7 LR2 ;;
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR15 ; SET LR4 CR0 ; SET LR5 CR0 ; SET LR3 LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
    INC LR7 1 ;;
yloop:
{% for dy in range(-1,2) %}{% for dx in range(-1,2) %}{{ tap(dy,dx) }}{% endfor %}{% endfor %}
    SET LR7 LR2 ; INC LR4 1 ;;
    INC LR7 2 ;;
    ADD LR5 LR5 {{ cr.in0_d3 }} ;;
    BLT.S LR4 {{ cr.in0_d2 }} yloop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR2 LR2 {{ cr.weight_stride }} ; INC LR6 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.cout }} cloop ;;
    SET LR2 CR0 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.in0_d3 }} xloop ;;
    HALT ;;
