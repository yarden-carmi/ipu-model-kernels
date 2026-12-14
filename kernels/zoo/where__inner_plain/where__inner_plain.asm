{% set full = cr.masks ~ '.L' %}
{% set tail = cr.masks ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qa = cr.qf_a ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set group = 28 * in1_d3 %}
{% set last = ((in1_d2 - 1) % 28 + 1) * in1_d3 %}
{% set groups = (in1_d2 + 27) // 28 %}
{% set skip = (group + 127) // 128 - (last + 127) // 128 %}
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

{% macro gate() %}
    # Saturate the absolute predicate; its complement is exactly 0 or 1.
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE relu {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR15 ;;
{% endmacro %}

    LD.MULT R1 LR1 {{ cr.a }} ; SET LR0 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR13 128 ; INC LR15 1 ;;
    {{ literal('LR6', last if groups == 1 else group) }}
{% if last != group %}
    {{ literal('LR7', groups) }}
{% endif %}
output_row:
    {{ literal('LR2', out0_d2) }}
output_chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR12 LR13 ;;
    BLT.S LR13 LR2 gate_row ;;
    SET LR12 LR2 ;;
gate_row:
    {{ gate() }}
    SUB LR2 LR2 LR12 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.EE LR13 CR0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD.FIRST ;;
gather_lane:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.RC.VE LR13 LR5 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD10 LRD10 7 ;;
    ADDBI LRD10 1 ; INC LR5 1 ; DEC LR6 1 ;;
    DEC LR12 1 ; BNE LR6 CR0 gather_chunk_edge ;;
{% if last != group %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 gather_channel_edge ;;
    BNE LR7 LR15 gather_full_group ;;
    {{ literal('LR6', last) }}
    B gather_advance_row ;;
gather_channel_edge:
{% if skip %}
    {{ literal('LR3', skip) }}
    ADD LR4 LR4 LR3 ;;
{% endif %}
    {{ literal('LR7', groups) }}
gather_full_group:
{% endif %}
    {{ literal('LR6', last if groups == 1 else group) }}
    B gather_advance_row ;;
gather_chunk_edge:
    BNE LR5 LR13 gather_continue ;;
gather_advance_row:
    INC LR4 1 ; SET LR5 CR0 ;;
gather_continue:
    BNE LR12 CR0 gather_lane ;;
    LD.MULT.CYCLIC LR15 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD ;;
{% if out0_d2 % 128 %}
    BEQ LR2 CR0 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
{% if out0_d2 % 128 %}
    INC LR1 1 ; B output_chunk ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ;;
{% endif %}
    INC LR1 1 ;;
    BNE LR2 CR0 output_chunk ;;
    BNE LR1 LR14 output_row ;;
    HALT ;;
