{% set iq = cr.qf_in0 ~ '.L' %}
{% set fq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set rows = (in1_d2 + 128 // in1_d3 - 1) // (128 // in1_d3) %}
{% macro dot(op, width, extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; {{ op }} LR0 {{ width }} {{ extra }} ;;
{% endmacro %}
{% macro mulrow(width, extra='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ width }}.L {{ fq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }}.L {{ oq }} {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR9 1 ; DEC LR4 1 ; DEC LR5 1 ;;
    INC LR11 1 ; INC LR12 2 ; INC LR13 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR9 ; INC LR9 1 ;;
{% endfor %}
channel:
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    {{ dot('AGG.SUM.FIRST', ds, '; INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.coeff) }}
    {{ dot('AGG.SUM', ds, '; INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.coeff) }}
    {{ dot('AGG.SUM', ds, '; INC LR1 1') }}
{% if s0_k > 128 %}
    BGE.S LR1 LR14 bias ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    {{ dot('AGG.SUM', ds, '; INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.coeff) }}
    {{ dot('AGG.SUM', ds, '; INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.coeff) }}
    {{ dot('AGG.SUM', ds, '; INC LR1 1') }}
    BLT.S LR1 LR14 chunk ;;
bias:
{% endif %}
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
{% for i in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR0 {{ one }} {% if not loop.last %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }}{% else %}; ACTIVATE.QUANTIZE relu6 {{ one }} {{ iq }} {{ cr.gate }} LR0{% endif %} ;;
{% endfor %}
    {# The singleton clamp keeps its own scale, including just above the lower knee.
       Blend the table lookup with the linear interpolant of the clipped ramp. #}
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.guard }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ one }} {{ iq }} {{ cr.gate }} LR11 ; LD.MULT.CYCLIC LR11 {{ cr.guard }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.gate }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.guard }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ one }} {{ fq }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
{% if rows <= 32 %}
{% for r in range(rows) %}
    {{ mulrow(cr.tail if loop.last else cr.spatial, '' if loop.last else '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR0') }}
{% endfor %}
{% else %}
    ADD LR10 LR4 LR15 ;;
    DEC LR10 2 ;;
plane:
    {{ mulrow(cr.spatial, '; LD.MULT.CYCLIC LR3 ' ~ cr.in1 ~ ' LR0 ; BLT.S LR4 LR10 plane') }}
    {{ mulrow(cr.tail) }}
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_n }} channel ;;
    HALT ;;
