{% set chunks = (k + 127) // 128 %}
{% macro group(label, slots) %}
{% for slot in range(slots) %}
    SET LR3 LR10 ;;
{% set ns = namespace(pos=0) %}
{% for segment in range((in0_d3 + 254) // 128) %}
{% if ns.pos < in0_d3 %}
{% set lane = (slot * in0_d3 + ns.pos) % 128 %}
{% set count = [128 - lane, in0_d3 - ns.pos] | min %}
    SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR11 {{ lane }} ; INC LR15 {{ count }} ;;
{{ label }}_s{{ slot }}_p{{ segment }}:
    SET LR6 LR3 ; SET LR7 LR9 ; SET LR4 {{ cr.chunks }} {% if chunks == 1 %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; INC LR7 1 ; {% if chunks == 1 %}LD.MULT R0 LR7 {{ cr.w }}{% else %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
{{ label }}_s{{ slot }}_c{{ segment }}:
{% if chunks != 1 %}    LD.MULT R0 LR7 {{ cr.w }} ;;
{% endif %}    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
{% if chunks == 1 %}    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ;;
{% else %}    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR7 1 ; DEC LR4 1 ; BNE LR4 CR1 {{ label }}_s{{ slot }}_c{{ segment }} ;;
{% endif %}    ADD LR3 LR3 {{ cr.chunks }} ; INC LR11 1 ; DEC LR15 1 ; BNE LR15 CR1 {{ label }}_s{{ slot }}_p{{ segment }} ;;
{% set ns.pos = ns.pos + count %}
{% if (slot * in0_d3 + ns.pos) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% elif ns.pos == in0_d3 and slot == slots - 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.group_tail if slots == 4 else cr.last_tail) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    ADD LR9 LR9 LR1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 {{ cr.batches }} ;;
batch:
    SET LR10 LR8 ; SET LR14 {{ cr.height }} ;;
row:
    SET LR9 CR0 ;;
{% if n // 4 %}
    SET LR13 CR0 ;;
    INC LR13 {{ n // 4 }} ;;
groups:
    {{ group('g', 4) }}
    DEC LR13 1 ; BNE LR13 CR1 groups ;;
{% endif %}
{% if n % 4 %}
    {{ group('t', n % 4) }}
{% endif %}
    ADD LR10 LR10 {{ cr.row_stride }} ; DEC LR14 1 ; BNE LR14 CR1 row ;;
    ADD LR8 LR8 LR2 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
