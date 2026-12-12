{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% macro dot_next(runtime=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% if runtime %} ; DEC LR5 1 ; BNE LR5 CR1 dot{% endif %} ;;
{% endmacro %}
{% macro clear(advance=false) %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR2 LR12{% if advance %} ; INC LR1 1{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ;;
    {{ clear(true) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR11 CR0 ; DEC LR12 1 ;;
    INC LR11 127 ; SET LR7 LR12 ;;
batch:
    SET LR8 LR12 ; SET LR9 {{ cr.channels }} ; SET LR10 CR0 ;;
    {{ clear() }}
channel:
    SET LR3 LR7 ; SET LR6 {{ cr.out0_d1 }} ;;
pixel:
    SET LR5 {{ cr.chunks }} ; INC LR3 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADD LR4 LR8 CR1 ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{ dot_next() }}
{% endfor %}
{% else %}
dot:
    {{ dot_next(true) }}
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ full }} ; DEC LR6 1 ; BLT.S LR2 LR11 pixel_next ;;
    {{ store(full) }}
pixel_next:
    BNE LR6 CR0 pixel ;;
    SET LR8 LR4 ; DEC LR9 1 ; BEQ LR10 CR0 first_channel ;;
    SET LR10 CR0 ; BEQ LR2 LR12 pair_done ;;
    {{ store(cr.tail ~ '.L') }}
pair_done:
    BNE LR9 CR0 channel ;;
    SET LR7 LR3 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
first_channel:
    SET LR10 CR1 ; B channel ;;
