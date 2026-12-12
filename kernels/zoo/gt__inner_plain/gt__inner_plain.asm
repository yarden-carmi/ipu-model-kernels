{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set xs = (in0_d2 + 127) // 128 %}
{% set spatial = in1_d2 * in1_d3 %}
{% set channel_chunks = (in1_d1 + 127) // 128 %}
{% set ytail = (out1_d1 - 1) % 128 + 1 %}
{% macro adjust(op, reg, amount) %}
{% for _ in range(amount // 255) %}
    {{ op }} {{ reg }} 255 ;;
{% endfor %}
{% if amount % 255 %}
    {{ op }} {{ reg }} {{ amount % 255 }} ;;
{% endif %}
{% endmacro %}

# Starting with gain*x in R_ACC, derive the exact complement and predicate.
{% macro gate() %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ;;
{% endmacro %}

# Divide a nonnegative logical offset in place, adding the quotient times
# the physical row stride to the pointer. Only size-derived bits are emitted.
{% macro locate(rem, ptr, unit, stride, limit, tag) %}
{% for bit in range(30, -1, -1) %}
{% set step = 2 ** bit %}
{% if step * unit < limit %}
    {{ adjust('DEC', rem, step * unit) }}
    BLT.S {{ rem }} CR0 {{ tag }}_restore_{{ bit }} ;;
    {{ adjust('INC', ptr, step * stride) }}
    BEQ CR0 CR0 {{ tag }}_next_{{ bit }} ;;
{{ tag }}_restore_{{ bit }}:
    {{ adjust('INC', rem, step * unit) }}
{{ tag }}_next_{{ bit }}:
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    {{ adjust('INC', 'LR3', in0_d0 * in0_d1) }}
    SET LR15 CR0 ; LD.MULT R1 LR0 {{ cr.a }} ;;
    INC LR15 128 ;;
predicate_group:
    SET LR2 CR0 ;;
    INC LR2 {{ xs }} ;;
predicate_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; DEC LR2 1 ;;
    {{ gate() }}
    BEQ LR2 CR0 predicate_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ CR0 CR0 predicate_row ;;
predicate_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 predicate_group ;;

    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
column:
    SET LR5 CR0 ;;
    INC LR5 {{ out1_d1 }} ;;
    SET LR6 LR3 ; SET LR7 LR4 ;;
selected_row:
    # LR6 is the first spatial row, LR2 the column. Gather the gain
    # products directly into the consumer's outer-lane row.
    SET LR9 LR2 ; SET LR10 LR6 ; SET LR8 CR0 ;;
    {{ locate('LR9', 'LR10', 128, 1, in0_d2, 'x_col') }}
    SET LR14 LR15 ;;
{% if ytail != 128 %}
    BGE.S LR5 LR15 x_count_ready ;;
    SET LR14 LR5 ;;
x_count_ready:
{% endif %}
    DEC LR14 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
x_lane:
    MULT.EE LR9 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR10 {{ xs }} ; BEQ LR8 LR14 x_done ;;
    INC LR8 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ CR0 CR0 x_lane ;;
x_done:
    INC LR8 1 ;;
    {{ gate() }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ; SET LR10 LR8 ;;

    # Split the flattened merge-view offset into its channel and spatial
    # coordinates once, then advance it by one logical image row per lane.
    SET LR11 CR0 ; SET LR12 LR7 ;;
b_channel:
    BLT.S LR12 {{ cr.limits }}.H b_channel_ready ;;
    SUB LR12 LR12 {{ cr.limits }}.H ; INC LR11 1 ; BEQ CR0 CR0 b_channel ;;
b_channel_ready:
    SET LR8 CR0 ; SET LR9 CR0 ;;
b_lane:
{% if in1_d0 == 1 and channel_chunks == 1 %}
    # With one batch and one channel chunk, the split coordinates are
    # already the physical row and lane. No address decomposition per lane.
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.RC.VE LR15 LR11 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR10 1 ; BEQ LR10 CR1 b_done ;;
{% else %}
    SET LR14 LR11 ;;
{% if in1_d0 > 1 %}
    SET LR13 CR0 ;;
    {{ locate('LR14', 'LR13', in1_d1, spatial * channel_chunks, in1_d0 * in1_d1, 'b_batch') }}
{% endif %}
    # Rows are [batch, spatial, channel chunk], lanes are channels.
{% if channel_chunks == 1 %}
{% if in1_d0 > 1 %}
    ADD LR13 LR13 LR12 ;;
{% else %}
    SET LR13 LR12 ;;
{% endif %}
{% else %}
    SET LR0 CR0 ;;
{% for bit in range(30, -1, -1) if 2 ** bit <= channel_chunks %}
    ADD LR0 LR0 LR0 {% if (channel_chunks // (2 ** bit)) % 2 %}; ADD LR0 LR0 LR12{% endif %} ;;
{% endfor %}
{% if in1_d0 > 1 %}
    ADD LR13 LR13 LR0 ; SET LR0 CR0 ;;
{% else %}
    SET LR13 LR0 ; SET LR0 CR0 ;;
{% endif %}
    {{ locate('LR14', 'LR13', 128, 1, in1_d1, 'b_chunk') }}
{% endif %}
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    MULT.RC.VE LR15 LR14 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR10 1 ; BEQ LR10 CR1 b_done ;;
{% endif %}
    ADDBI LRD8 1 {% if out1_d2 // spatial %}; INC LR11 {{ out1_d2 // spatial }}{% endif %} ;;
{% if out1_d2 % spatial %}
    {{ adjust('INC', 'LR12', out1_d2 % spatial) }}
    SUB LR12 LR12 {{ cr.limits }}.H ;;
    BLT.S LR12 CR0 b_same_channel ;;
    INC LR11 1 ; BEQ CR0 CR0 b_lane ;;
b_same_channel:
    ADD LR12 LR12 {{ cr.limits }}.H ;;
{% endif %}
    BEQ CR0 CR0 b_lane ;;
b_done:
    SET LR13 LR1 ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ;;
{% if ytail != 128 %}
    BLT.S LR5 LR15 selected_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ full }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ; BEQ CR0 CR0 selected_next ;;
{% if ytail != 128 %}
selected_tail:
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ;;
{% endif %}
selected_next:
    INC LR1 1 ; DEC LR5 128 ;;
    BGE.S CR0 LR5 column_next ;;
    SET LR14 CR0 ;;
    INC LR14 {{ out1_d2 }} ;;
{% for _ in range(7) %}
    ADD LR14 LR14 LR14 ;;
{% endfor %}
    {{ adjust('INC', 'LR6', 128 * xs) }}
    ADD LR7 LR7 LR14 ; BEQ CR0 CR0 selected_row ;;
column_next:
    BEQ LR1 {{ cr.limits }}.L done ;;
    INC LR2 1 ; INC LR4 1 ;;
    SET LR13 LR2 ;;
    DEC LR13 {{ out1_d2 }} ;;
    BNE LR13 CR0 column ;;
    SET LR2 CR0 ;;
    {{ adjust('INC', 'LR3', in0_d1 * xs) }}
{% set skip = (out1_d1 - 1) * out1_d2 %}
    SET LR13 CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if 2 ** bit <= skip %}
    ADD LR13 LR13 LR13 ;;
{% if (skip // (2 ** bit)) % 2 %}
    INC LR13 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    ADD LR4 LR4 LR13 ; BEQ CR0 CR0 column ;;
done:
    HALT ;;
