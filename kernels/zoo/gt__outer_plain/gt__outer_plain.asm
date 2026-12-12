{% set full = cr.mask ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set group_words = 28 * in1_d3 %}
{% set group_rows = (group_words + 127) // 128 %}
{% macro literal(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for digit in ('%x' % value) %}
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

# Starting with gain*x in R_ACC, derive the complement and predicate.
{% macro gate() %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ;;
{% endmacro %}
{% macro store(out, ds, row) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') if out == 'out0' else act_out1 | default('identity') }} {{ ds }} {{ cr['qf_' ~ out] }}.L {{ cr[out] }} {{ row }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ; LD.MULT R1 LR0 {{ cr.a }} ;;
    INC LR15 128 ;;
    {{ literal('LR3', group_words) }}
    {{ literal('LR6', ((in1_d2 + 27) // 28) * group_rows) }}
column:
    {{ literal('LR5', out1_d1) }}
    SET LR7 LR4 ;;
selected_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    {{ gate() }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ; SET LR10 LR15 ;;
    BGT.S LR5 LR15 predicate_full ;;
    {{ store('out0', cr.tail ~ '.L', 'LR1') }}
    B predicate_saved ;;
predicate_full:
    {{ store('out0', full, 'LR1') }}
predicate_saved:
    BGE.S LR5 LR15 count_ready ;;
    SET LR10 LR5 ;;
count_ready:
    SET LR11 CR0 ; SET LR12 LR7 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    {{ literal('LR14', out1_d2) }}
# Split the merge-view offset into the packed channel base and spatial offset.
b_channel:
    BLT.S LR12 {{ cr.limits }}.H b_channel_ready ;;
    SUB LR12 LR12 {{ cr.limits }}.H ; ADD LR11 LR11 LR6 ; B b_channel ;;
b_channel_ready:
    SET LR13 LR11 ; SET LR0 LR12 ;;
{% if in1_d2 > 28 %}
b_group:
    BLT.S LR0 LR3 b_word ;;
    SUB LR0 LR0 LR3 ;;
    {{ literal('LR14', group_rows) }}
    ADD LR13 LR13 LR14 ; B b_group ;;
b_word:
    {{ literal('LR14', out1_d2) }}
{% endif %}
b_row:
    BLT.S LR0 LR15 b_read ;;
    DEC LR0 128 ; INC LR13 1 ; B b_row ;;
b_read:
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    SET LR13 LR0 ; SET LR0 CR0 ;;
    MULT.RC.VE LR15 LR13 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR10 1 ; BEQ LR10 CR1 b_done ;;
    ADDBI LRD8 1 ; ADD LR12 LR12 LR14 ;;
    B b_channel ;;
b_done:
    SET LR13 LR1 ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ;;
    BGT.S LR5 LR15 selected_full ;;
    {{ store('out1', cr.tail ~ '.H', 'LR1') }}
    B selected_next ;;
selected_full:
    {{ store('out1', full, 'LR1') }}
selected_next:
    INC LR1 1 ; DEC LR5 128 ;;
    BGE.S CR0 LR5 column_next ;;
    {{ literal('LR14', 128 * out1_d2) }}
    ADD LR7 LR7 LR14 ; B selected_row ;;
column_next:
    BEQ LR1 {{ cr.limits }}.L done ;;
    INC LR2 1 ; INC LR4 1 ;;
    {{ literal('LR14', out1_d2) }}
    BNE LR2 LR14 column ;;
    SET LR2 CR0 ;;
    {{ literal('LR14', (out1_d1 - 1) * out1_d2) }}
    ADD LR4 LR4 LR14 ; B column ;;
done:
    HALT ;;
