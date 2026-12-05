{% macro tap(next=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 {% if next %}; ADD LR2 LR2 {{ cr.spatial }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
{% macro weights() %}
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.w }} ; SET LR3 CR0 ; SET LR12 LR13 ;;
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.w }} ; DEC LR3 1 ; DEC LR12 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR14 {{ cr.in0_d0 }} ;;
    SET LR15 CR0 ; DEC LR5 1 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR6 {{ cr.n }} ; SET LR4 CR0 ;;
channel:
    SET LR8 CR0 ; SET LR9 {{ cr.spatial }} ;;
row:
    SET LR11 LR4 ; ADD LR2 LR15 LR8 ; SET LR10 CR0 ;;
    DEC LR11 1 ; INC LR10 {{ (k - 1) // 32 }} ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if k > 32 %}
block:
    {{ weights() }}
{% for i in range(32) %}{{ tap() }}{% endfor %}
    DEC LR10 1 ; BNE LR10 CR1 block ;;
{% endif %}
    {{ weights() }}
{% for i in range((k - 1) % 32 + 1) %}{{ tap(i + 1 < (k - 1) % 32 + 1) }}{% endfor %}
    DEC LR9 1 ;;
    BNE LR9 CR0 fullrow ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ;;
    B rowdone ;;
fullrow:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.rowmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ;;
rowdone:
    BNE LR9 CR0 row ;;
    ADD LR4 LR4 {{ cr.wrows }} ; DEC LR6 1 ;;
    BNE LR6 CR0 channel ;;
    ADD LR15 LR15 {{ cr.batch }} ; DEC LR14 1 ;;
    BNE LR14 CR0 batch ;;
    HALT ;;
