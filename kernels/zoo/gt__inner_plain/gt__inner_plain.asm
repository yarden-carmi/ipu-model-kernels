{% set full = cr.mask ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set groups = in0_d0 * in0_d1 %}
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

# Reuse the original saturating gate. Slot 128 retains its complement.
{% macro gate() %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ;;
{% endmacro %}

{% macro select(ds0, ds1, count, tag) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds0 }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ count }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{{ tag }}_lane:
    # Only the matching lane of the broadcast product is kept. Advance
    # the physical input pointer at either a logical or hardware row end.
    MULT.RC.VE LR15 LR6 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR7 1 ; DEC LR10 1 ;;
    INC LR6 1 ;;
    BEQ LR7 CR0 {{ tag }}_logical_end ;;
{% if in1_d3 > 128 %}
    BEQ LR6 LR15 {{ tag }}_physical_end ;;
{% endif %}
    BNE LR10 CR0 {{ tag }}_advance ;;
    BEQ CR0 CR0 {{ tag }}_finish ;;
{{ tag }}_logical_end:
    SET LR7 {{ cr.limits }}.H ;;
{% if in1_d3 > 128 %}
{{ tag }}_physical_end:
{% endif %}
    SET LR6 CR0 ; INC LR5 1 ;;
    BEQ LR10 CR0 {{ tag }}_finish ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
{{ tag }}_advance:
    ADDBI LRD8 1 ; BEQ CR0 CR0 {{ tag }}_lane ;;
{{ tag }}_finish:
    SET LR11 LR1 ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ ds1 }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 {{ cr.limits }}.H ; SET LR15 CR0 ;;
    INC LR15 128 ; LD.MULT R1 LR0 {{ cr.a }} ;;
    {{ literal('LR3', groups) }}
row_group:
    SET LR2 {{ cr.limits }}.L ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; DEC LR2 1 ;;
    {{ gate() }}
{% if in0_d2 % 128 %}
    BEQ LR2 CR0 row_tail ;;
{% endif %}
    {{ select(full, full, 128, 'full') }}
    INC LR1 1 ; BNE LR2 CR0 row ;;
{% if in0_d2 % 128 %}
    BEQ CR0 CR0 next_group ;;
row_tail:
    {{ select(cr.tail ~ '.L', cr.tail ~ '.H', in0_d2 % 128, 'tail') }}
    INC LR1 1 ;;
next_group:
{% endif %}
    DEC LR3 1 ;;
    BNE LR3 CR0 row_group ;;
    HALT ;;
