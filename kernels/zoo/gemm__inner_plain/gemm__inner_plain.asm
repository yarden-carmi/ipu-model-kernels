{% set c = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR8', 'LR15'] %}
{% macro dot(j) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if j == 0 %}.FIRST{% endif %} LR2 {{ cr.full }}.L{% if j < c - 1 %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% else %} ; ADD LR14 LR14 {{ cr.stride }}{% endif %}{% if j == 0 %} ; INC LR2 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    INC LR1 128 ; INC LR8 128 ; SET LR15 CR0 ;;
    INC LR8 128 ; INC LR15 128 ; SET LR7 CR0 ;;
    INC LR15 128 ; SET LR4 CR0 ; SET LR11 {{ cr.out0_d2 }} ;;
    SET LR12 CR0 ; DEC LR4 1 ; DEC LR7 1 ;;
    DEC LR12 1 ;;
feature:
{% for j in range(c) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slots[j] }} ; INC LR4 1 ;;
{% endfor %}
{% if bias %}
    LD.MULT R1 LR12 {{ cr.b }} ; INC LR12 1 ;;
{% endif %}
    SET LR13 CR0 ; SET LR9 {{ cr.rows }} ;;
tile:
    SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ;;
position:
    SET LR14 LR13 ;;
{% for b in range(out0_d0) %}
    LD.MULT R0 LR14 {{ cr.in0 }} ; SET LR3 LR14 ;;
{% for j in range(c) %}{{ dot(j) }}{% endfor %}
{% endfor %}
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last }} position ;;
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;
    DEC LR11 1 ; BNE LR11 CR1 feature ;;
    HALT ;;
