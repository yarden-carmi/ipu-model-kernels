{% set full = cr.mask ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qa = cr.qf_a ~ '.L' %}
{% set groups = in0_d0 * in0_d1 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set b_group = 28 * in1_d3 %}
{% set b_rows = (b_group + 127) // 128 %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for digit in ('%x' % n) %}
{% if not loop.first %}
{% for _ in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if digit != '0' %}
    INC {{ reg }} {{ '0123456789abcdef'.index(digit) }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro product(dst, src, n) %}
    SET {{ dst }} {{ src }} ;;
{% for bit in range(30,-1,-1) %}
{% if n // (2 ** bit) >= 2 %}
    ADD {{ dst }} {{ dst }} {{ dst }} ;;
{% if (n // (2 ** bit)) % 2 %}
    ADD {{ dst }} {{ dst }} {{ src }} ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}

{% macro split(rem, row, temp, divisor, step, tag) %}
    {{ literal(temp, divisor) }}
{{ tag }}:
    BLT.S {{ rem }} {{ temp }} {{ tag }}_end ;;
    SUB {{ rem }} {{ rem }} {{ temp }} ; INC {{ row }} {{ step }} ; B {{ tag }} ;;
{{ tag }}_end:
{% endmacro %}

# Reuse the saturating gate. Slot 128 retains its complement.
{% macro gate(q) %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
{% endmacro %}

{% macro store(out, ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') if out == 'out0' else act_out1 | default('identity') }} {{ ds }} {{ cr['qf_' ~ out] }}.L {{ cr[out] }} LR1 ;;
{% endmacro %}

# Both gathers walk the same 64-item group: batch is the inner lane
# and y advances on batch wrap. LR12 is the exclusive y endpoint.
{% macro advance(tag) %}
    INC LR4 1 ; INC LR6 1 ;;
{% if out1_d0 > 1 %}
    {{ literal('LR14', out1_d0) }}
    BLT.S LR6 LR14 {{ tag }}_continue ;;
{% endif %}
    SET LR6 CR0 ; INC LR5 1 ;;
    BEQ LR5 LR12 {{ tag }}_done ;;
{{ tag }}_continue:
    BNE LR4 LR15 {{ tag }}_lane ;;
{{ tag }}_done:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ; LD.MULT R1 LR0 {{ cr.a }} ;;
    INC LR15 128 ;;
    {{ literal('LR3', groups) }}
predicate_group:
    {{ literal('LR2', chunks) }}
predicate_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; DEC LR2 1 ;;
    {{ gate(qa) }}
{% if in0_d2 % 128 %}
    BEQ LR2 CR0 predicate_tail ;;
{% endif %}
    {{ store('out0', full) }}
    INC LR1 1 ; BNE LR2 CR0 predicate_row ;;
{% if in0_d2 % 128 %}
    B predicate_next ;;
predicate_tail:
    {{ store('out0', cr.tail ~ '.L') }}
    INC LR1 1 ;;
predicate_next:
{% endif %}
    DEC LR3 1 ;;
    BNE LR3 CR0 predicate_group ;;

    SET LR1 CR0 ; SET LR2 CR0 ;;
column:
    SET LR3 CR0 ;;
group:
    SET LR12 LR3 ;;
    INC LR12 64 ;;
    {{ literal('LR14', out1_d1) }}
    BLT.S LR12 LR14 group_ready ;;
    SET LR12 LR14 ;;
group_ready:
    SET LR5 LR3 ; SET LR6 CR0 ;;
selected_row:
    SET LR10 LR5 ; SET LR11 LR6 ; SET LR4 CR0 ;;
x_lane:
    {{ product('LR7', 'LR5', chunks) }}
{% if in0_d0 > 1 %}
    {{ product('LR13', 'LR6', in0_d1 * chunks) }}
    ADD LR7 LR7 LR13 ;;
{% endif %}
    SET LR14 LR2 ;;
{% if chunks > 1 %}
x_chunk:
    BLT.S LR14 LR15 x_read ;;
    DEC LR14 128 ; INC LR7 1 ; B x_chunk ;;
x_read:
{% endif %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR14 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; AGG.MAX.FIRST LR4 {{ full }} ;;
    {{ advance('x') }}

    {{ gate(qa) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ; SET LR5 LR10 ; SET LR6 LR11 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
b_lane:
    {{ product('LR7', 'LR5', out1_d2) }}
{% if out1_d0 > 1 %}
    {{ product('LR13', 'LR6', out1_d1 * out1_d2) }}
    ADD LR7 LR7 LR13 ;;
{% endif %}
    ADD LR7 LR7 LR2 ; SET LR13 CR0 ;;
    {{ split('LR7', 'LR13', 'LR14', in1_d2 * in1_d3 * 8, ((in1_d2 + 27) // 28) * b_rows * 8, 'b_channel_block') }}
    {{ split('LR7', 'LR13', 'LR14', in1_d2 * in1_d3, ((in1_d2 + 27) // 28) * b_rows, 'b_channel') }}
{% if in1_d2 > 28 %}
    {{ split('LR7', 'LR13', 'LR14', b_group, b_rows, 'b_group') }}
{% endif %}
    B b_row ;;
b_row:
    BLT.S LR7 LR15 b_read ;;
    DEC LR7 128 ; INC LR13 1 ; B b_row ;;
b_read:
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    MULT.RC.VE LR15 LR7 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ;;
    ADDBI LRD8 1 ;;
    {{ advance('b') }}

    SET LR13 LR1 ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD ;;
    BEQ LR4 LR15 selected_full ;;
    {{ literal('LR14', out1_d1) }}
    BEQ LR12 LR14 selected_tail ;;
    {{ store('out1', cr.mask ~ '.H') }}
    B selected_next ;;
selected_tail:
    {{ store('out1', cr.tail ~ '.H') }}
    B selected_next ;;
selected_full:
    {{ store('out1', full) }}
selected_next:
    INC LR1 1 ; BNE LR5 LR12 selected_row ;;
    SET LR3 LR12 ;;
    {{ literal('LR14', out1_d1) }}
    BLT.S LR3 LR14 group ;;
    INC LR2 1 ;;
    {{ literal('LR14', out1_d2) }}
    BLT.S LR2 LR14 column ;;
    HALT ;;
