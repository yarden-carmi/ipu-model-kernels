{% set f = cr.full ~ '.L' %}
{% macro mul(lane, first=false) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ;;
    {{ mul('CR1', true) }}
{% for j in range((s0_k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    INC LR2 1 ;;
{% set count = [128, s0_k - j * 128] | min %}
{% if count > 1 %}
    SET LR7 CR0 ; SET LR11 CR0 ; DEC LR3 1 ;;
    INC LR7 {{ count - 1 }} ; INC LR11 {{ count - 1 }} ;;
    DEC LR7 2 ;;
lane_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{ j }} ;;
{% endif %}
    MULT.RC.VE LR0 {{ 'LR11' if count > 1 else 'LR3' }} 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 last ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; BNE LR6 CR0 tile ;;
{% if s0_n % 128 %}
    B next ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
next:
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
