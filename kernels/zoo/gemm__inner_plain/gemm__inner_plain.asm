{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% macro dot_next(branch=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.weight }} ; INC LR3 1{% if branch %} ; DEC LR5 1 ; BNE LR5 CR0 dot{% endif %} ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ; SET LR12 CR0 ;;
row:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 128 ; SET LR2 CR0 ;;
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
    SET LR8 LR4 ; BLT.S LR2 LR6 next_channel ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qr }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.SUB ; SET LR10 CR0 ;; INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qr }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.calcq }}.L {{ cr.data }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
next_channel:
    BLT.S LR9 {{ cr.out0_d2 }} channel ;;
    SET LR5 LR12 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
rms_sum:
    LD.MULT.CYCLIC LR5 {{ cr.data }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ cr.calcq }}.L ; AGG.SUM LR6 {{ full }} ; INC LR5 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ lr.tiles }} rms_sum ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.calcq }}.L {{ cr.tmp }} LR0 ;;
    SET LR10 {{ lr.tiles }} ; SET LR11 {{ lr.tiles }} ;; INC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.norm_weight }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ cr.calcq }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR11 {{ cr.norm_weight }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.calcq }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ cr.calcq }}.L {{ cr.tmp }} LR0 ;;
    SET LR4 CR0 ; SET LR5 LR12 ; SET LR6 CR0 ;; INC LR4 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR4 ;;
rms_out:
    LD.MULT R0 LR5 {{ cr.data }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.calcq }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.calcq }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ full }} {{ cr.calcq }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; SET LR10 CR0 ;;
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR6 {{ cr.norm_weight }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR10 LR6 ;;
    ADD LR10 LR10 {{ lr.tiles }} ;;
    INC LR10 2 ; LD.MULT R0 LR10 {{ cr.norm_weight }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ lr.tiles }} rms_out ;;
    SET LR12 LR5 ;;
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR14 1 ;;
    BLT.S LR14 {{ lr.s2_rows }} row ;;
    HALT ;;
