{% set full = cr.mask ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qa = cr.qf_a ~ '.L' %}
{% set qp = cr.qf_out0 ~ '.L' %}
{% set groups = in0_d0 * in0_d1 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set b_group = 28 * in1_d3 %}
{% set b_last = ((in1_d2 - 1) % 28 + 1) * in1_d3 %}
{% set b_rows = (b_group + 127) // 128 %}
{% set b_partial_start = ((in1_d2 - 1) // 28) * b_rows %}
{% set b_partial_end = b_partial_start + (b_last + 127) // 128 %}
{% set b_channel_rows = b_partial_start + b_rows %}
{% set run = 16 * out1_d2 %}
{% set last = ((out1_d1 - 1) % 16 + 1) * out1_d2 %}
{% set skip = (run + 127) // 128 - (last + 127) // 128 %}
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

# Starting with gain*x, saturate and take two complements to make 0/1.
{% macro gate(q) %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
{% endmacro %}

{% macro store(out, ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') if out == 'out0' else act_out1 | default('identity') }} {{ ds }} {{ cr['qf_' ~ out] }}.L {{ cr[out] }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ; LD.MULT R1 LR0 {{ cr.a }} ;;
    INC LR15 128 ;;
    {{ literal('LR3', groups) }}
predicate_group:
    {{ literal('LR2', chunks) }}
predicate_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; DEC LR2 1 ;;
    {{ gate(qp) }}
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

# Advance independent logical cursors through the two differently padded inputs.
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {{ literal('LR7', in0_d2) }}
    {{ literal('LR10', b_last if in1_d2 < 28 else b_group) }}
    {{ literal('LR11', out1_d0 * out1_d1 * out1_d2) }}
batch:
    {{ literal('LR2', out1_d1 * out1_d2) }}
group:
    {{ literal('LR3', run) }}
    BLT.S LR3 LR2 selected_row ;;
    SET LR3 LR2 ;;
selected_row:
    MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; SET LR4 CR0 ;;
x_lane:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; AGG.MAX.FIRST LR4 {{ full }} ;;
    INC LR6 1 ; DEC LR7 1 ; INC LR4 1 ;;
    DEC LR3 1 ;;
    BNE LR7 CR0 x_chunk ;;
    {{ literal('LR7', in0_d2) }}
    B x_next_row ;;
x_chunk:
    BNE LR6 LR15 x_continue ;;
x_next_row:
    INC LR5 1 ; SET LR6 CR0 ;;
x_continue:
    BEQ LR3 CR0 x_done ;;
    BNE LR4 LR15 x_lane ;;
x_done:
    SUB LR2 LR2 LR4 ; SUB LR11 LR11 LR4 ;;
    {{ gate(qa) }}
    SET LR14 CR0 ;;
    INC LR14 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR14 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 LR4 ;;
b_lane:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.RC.VE LR15 LR13 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ;;
    ADDBI LRD8 1 ;;
    INC LR13 1 ; DEC LR10 1 ; DEC LR14 1 ;;
    BNE LR10 CR0 b_chunk ;;
{% if b_last != b_group %}
    # At a group boundary, LR13 is dead. Use it to identify the group
    # within the channel, then skip any wholly padded rows of its tail.
    INC LR12 1 ;;
    SET LR13 LR12 ;;
    {{ literal('LR15', b_channel_rows) }}
b_channel_mod:
    BLT.S LR13 LR15 b_channel_pos ;;
    SUB LR13 LR13 LR15 ; B b_channel_mod ;;
b_channel_pos:
{% if b_partial_end < b_channel_rows %}
    {{ literal('LR15', b_partial_end) }}
    BNE LR13 LR15 b_group_size ;;
    {{ literal('LR15', b_channel_rows - b_partial_end) }}
    ADD LR12 LR12 LR15 ; SET LR13 CR0 ;;
b_group_size:
{% endif %}
    {{ literal('LR15', b_partial_start) }}
    BEQ LR13 LR15 b_short_group ;;
    {{ literal('LR10', b_group) }}
    B b_group_ready ;;
b_short_group:
    {{ literal('LR10', b_last) }}
b_group_ready:
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; B b_continue ;;
{% else %}
    {{ literal('LR10', b_group) }}
    B b_next_row ;;
{% endif %}
b_chunk:
    BNE LR13 LR15 b_continue ;;
b_next_row:
    INC LR12 1 ; SET LR13 CR0 ;;
b_continue:
    BNE LR14 CR0 b_lane ;;

    SET LR14 LR1 ;;
    INC LR14 1 ;;
    LD.MULT R0 LR14 {{ cr.a }} ;;
    SET LR14 CR0 ;;
    INC LR14 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD ;;
    BEQ LR4 LR15 selected_full ;;
    BEQ LR2 CR0 selected_tail ;;
    {{ store('out1', cr.mask ~ '.H') }}
    B selected_next ;;
selected_tail:
    {{ store('out1', cr.tail ~ '.H') }}
    B selected_next ;;
selected_full:
    {{ store('out1', full) }}
selected_next:
    INC LR1 1 ; BNE LR3 CR0 selected_row ;;
    BNE LR2 CR0 group ;;
{% if skip %}
    {{ literal('LR14', skip) }}
    MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ;;
selected_padding:
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ;;
    INC LR1 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 selected_padding ;;
{% endif %}
    BNE LR11 CR0 batch ;;
    HALT ;;
