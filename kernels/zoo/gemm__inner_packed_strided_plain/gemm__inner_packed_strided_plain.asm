{% set chunks = s0_k // 128 %}
{% set blocks = (s0_n + 127) // 128 %}
{% set tail = (s0_n - 1) % 128 + 1 %}
{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR6 1 ; BNE LR6 LR14 block ;;
{% endmacro %}
{% macro residual(step) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; ADD LR9 LR9 {{ step }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ; BNE LR8 LR15 channel ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; INC LR3 192 ; SET LR4 CR0 ;;
    ADD LR3 LR3 LR3 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ blocks }} ;;
    SUB LR14 LR13 CR1 ;;
    DEC LR5 1 ;;
    DEC LR4 1 ;;
position:
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR{{ i }} ; INC LR4 1 ;;
{% endfor %}
    SET LR6 CR0 ; ADD LR7 LR14 CR1 ; SET LR9 LR11 ;;
    SET LR10 LR12 ;;
block:
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR8 CR0 ; SET LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.w }} ; DEC LR8 1 ; INC LR15 127 {% if tail != 128 %}; BNE LR6 LR14 channel{% endif %} ;;
{% if tail != 128 %}
    DEC LR15 {{ 128 - tail }} ;;
{% endif %}
channel:
{% for i in range(chunks) %}
    MULT.RC.VV LR{{ i }} R0 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR8 {{ full }}{% if loop.first %} ; INC LR8 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1{% else %} ; LD.MULT R0 LR9 {{ cr.in1 }} ; SET LR13 LR10 ; INC.MODP2 LR10 {{ cr.rstep }} 7 {% if in1_d1 % 128 %}; BGE.S LR10 {{ cr.carry }} carry{% endif %}{% endif %} ;;
{% endfor %}
    {{ residual(cr.qstep ~ '.L') }}
finish_block:
    INC LR5 1 ;;
{% if tail != 128 %}
    BEQ LR6 LR14 tail_store ;;
    {{ store(cr.full) }}
    B position_end ;;
tail_store:
    {{ store(cr.tail) }}
{% else %}
    {{ store(cr.full) }}
{% endif %}
position_end:
    SUB LR15 LR1 CR1 ;;
    INC.MODP2 LR12 CR1 7 ; BLT.S LR12 LR15 advance ;;
    INC LR11 1 ;;
advance:
    ADD LR13 LR4 CR1 ;;
    BLT.S LR13 {{ cr.input_rows }} position ;;
    HALT ;;
{% if in1_d1 % 128 %}
carry:
    {{ residual(cr.qstep ~ '.H') }}
    B finish_block ;;
{% endif %}
