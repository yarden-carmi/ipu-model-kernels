{% set full = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR8 CR0 ;;
    {{ load() }} ;;
tile:
    SET LR5 LR2 ; SET LR7 {{ cr.s0_k }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.minusone }} ;;
{% if s0_k % 128 %}
    ADD LR12 LR6 LR7 ;;
    DEC LR12 1 ;;
    BLT.S LR12 {{ cr.last_lane }} lane ;;
    SET LR12 {{ cr.last_lane }} ;;
lane:
    MULT.RC.VE LR0 LR6 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ; INC LR6 1 ; DEC LR7 1 ; BLT.S LR6 LR12 lane ;;
    BEQ LR7 CR0 residual ;;
    INC LR5 1 ; B chunk ;;
{% else %}
lane:
    MULT.RC.VE LR0 LR6 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ; INC LR6 1 ; BLT.S LR6 {{ cr.last_lane }} lane ;;
    DEC LR7 128 ;;
    INC LR5 1 ; BNE LR7 CR0 chunk ;;
{% endif %}
residual:
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
{% if out0_d2 % 128 %}
    BEQ LR8 {{ lr.tiles }} last ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR4 1 ;;
    {{ load() }} ; BLT.S LR8 {{ lr.tiles }} tile ;;
    B next ;;
{% if out0_d2 % 128 %}
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
next:
{% if s0_k % 128 %}
    INC LR5 1 ;;
{% endif %}
    SET LR2 LR5 ; DEC {{ lr.rows }} 1 ; BNE {{ lr.rows }} CR1 row ;;
    HALT ;;
