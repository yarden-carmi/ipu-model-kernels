{% set full = cr.masks ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qa = cr.qf_a ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{% set tail = cr.masks ~ '.H' %}
{% macro gate(sign, dst) %}
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.{{ sign }}.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} {{ dst }} ;;
{% endmacro %}
{% macro divstep(tag, divisor, rows, limit) %}
{% for bit in range(30, -1, -1) %}
{% set factor = 2 ** bit %}
{% if divisor * factor <= limit %}
    {{ literal('LR9', divisor * factor) }}
    BLT.S LR7 LR9 {{ tag }}_{{ bit }} ;;
    SUB LR7 LR7 LR9 ;;
{% if rows * factor < 256 %}
    INC LR8 {{ rows * factor }} ;;
{% else %}
    {{ literal('LR9', rows * factor) }}
    ADD LR8 LR8 LR9 ;;
{% endif %}
{{ tag }}_{{ bit }}:
{% endif %}
{% endfor %}
{% endmacro %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% if n < 256 %}
    INC {{ reg }} {{ n }} ;;
{% else %}
{% for digit in ('%x' % n) %}
{% if not loop.first %}
{% for bit in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
    INC {{ reg }} {{ '0123456789abcdef'.index(digit) }} ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ; SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ;;
    SET LR14 CR1 ;;
output_row:
    {{ literal('LR10', out0_d2) }}
output_chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ gate('ADD', 'LR0') }}
    {{ gate('SUB', 'LR14') }}

    # A nonzero predicate lights one of the two signed gates. Clamp
    # their negated sum to -1, then form the two complementary weights.
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.MAX ;;
    # The MULT stage cannot consume R_ACC directly. Materialize the binary
    # weight, then encode each complement in its consumer's operand format.
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB ;;
    ADD LR8 LR1 LR2 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.selected }} LR8 ; LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.selected }} LR1 ;;
    INC LR1 1 ; DEC LR10 128 ;;
    BLT.S CR0 LR10 output_chunk ;;
    BNE LR1 LR2 output_row ;;

    # Gather directly into output columns. Only the predicate and the masked
    # constant go through scratch; the live branch retains its native scale.
    {% set stride = (out0_d2 + 127) // 128 %}
    {% set pack_elements = 28 * in1_d3 %}
    {% set pack_rows = (pack_elements + 127) // 128 %}
    {% set plane_rows = ((in1_d2 + 27) // 28) * pack_rows %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
transpose_batch:
    SET LR6 CR0 ; SET LR12 CR0 ;;
transpose_column:
    SET LR4 LR5 ; SET LR2 LR3 ; SET LR13 CR0 ;;
    SET LR9 LR12 ;;
    ADDB LRD12 LR6 ;;
    SET LR12 LR9 ;;
    {{ literal('LR10', out0_d1) }}
transpose_chunk:
    SET LR11 CR0 ; SET LR15 CR0 ;;
transpose_lane:
    SET LR7 LR2 ; SET LR8 CR0 ;;
    {% set spatial = in1_d2 * in1_d3 %}
    {{ divstep('plane', spatial, plane_rows, numel - 1) }}
    {{ divstep('pack', pack_elements, pack_rows, spatial - 1) }}
    {{ divstep('brick', 128, 1, [spatial, pack_elements] | min - 1) }}
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    SET LR9 {{ cr.single }}.H ;;
    LD.MULT.CYCLIC LR9 {{ cr.selected }} LR0 ; ADD LR9 LR9 LR4 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD12 LRD14 7 ; LD.MULT R0 LR4 {{ cr.selected }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ full }} {{ qa }} ; AGG.SUM LR11 {{ cr.single }}.L ; DEC LR10 1 ;;
    BEQ LR10 CR0 transpose_tail ;;
    ADD LR2 LR2 {{ cr.column_steps }}.H ;;
    ADD LR4 LR4 {{ cr.column_steps }}.L ; INC LR11 1 ; ADDBI LRD14 1 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR11 LR9 transpose_lane ;;
    {{ store(full) }}
    B transpose_chunk ;;
transpose_tail:
    {{ store(tail) }}
    INC LR3 1 ; INC LR6 1 ; INC LR12 1 ;;
    {{ literal('LR9', out0_d2) }}
    BGE.S LR12 LR9 transpose_next_batch ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR6 LR9 transpose_column ;;
    SET LR6 CR0 ; INC LR5 1 ; B transpose_column ;;
transpose_next_batch:
    {{ literal('LR9', (out0_d1 - 1) * out0_d2) }}
    ADD LR3 LR3 LR9 ;;
    SET LR5 LR4 ;;
    INC LR5 1 ;;
    {{ literal('LR9', out0_d0 * out0_d1 * stride) }}
    BLT.S LR5 LR9 transpose_batch ;;
    HALT ;;
