{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% macro dot_next(branch=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.weight }} ; INC LR3 1{% if branch %} ; DEC LR5 1 ; BNE LR5 CR0 dot{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ;;
row:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR2 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR11 CR0 ;;
channel:
    SET LR3 LR7 ; SET LR4 LR8 ; SET LR5 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    INC LR3 1 ;;
    LD.MULT R0 LR4 {{ cr.weight }} ;;
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}{{ dot_next() }}{% endfor %}
{% else %}
    DEC LR5 1 ;;
dot:
    {{ dot_next(true) }}
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; INC LR9 1 ;;
    INC LR4 1 ; INC LR2 1 ;;
    SET LR8 LR4 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    BEQ LR2 LR6 flush ;;
    BLT.S LR9 {{ lr.out0_d2 }} channel ;;
flush:
    ACTIVATE.QUANTIZE identity {{ full }} {{ qr }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.SUB ; SET LR10 CR0 ;;
    INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qr }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ;;
    LD.MULT R0 LR11 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_bias }}.L ; ACC.ADD ;;
    {% if out0_d2 % 128 %}
    BLT.S LR9 {{ lr.out0_d2 }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    B stored ;;
store_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    {% if out0_d2 % 128 %}stored:{% endif %}
    INC LR1 1 ; INC LR11 1 ; SET LR2 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    BLT.S LR9 {{ lr.out0_d2 }} channel ;;
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.rows }} row ;;
    HALT ;;
