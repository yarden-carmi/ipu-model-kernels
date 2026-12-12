{% set span = in0_d2 * in0_d3 %}
{% set group_rows = (span + 127) // 128 %}
{% set pad = group_rows * 128 - span %}
{% set hc = (out0_d1 + 127) // 128 %}
{% set ht = (out0_d1 - 1) % 128 + 1 %}
{% set full = cr.full ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qy = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.inf_mask ~ '.H' %}

{% macro num(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}
{% for bit in range(7) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (n // (2 ** shift)) % 128 %}
    INC {{ reg }} {{ (n // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

# LR2 is the logical index of the first element of this output row.
# LR11 is the phase within an input group; LR5/LR10 are its physical row/lane.
{% macro gather(tag, gain, width) %}
    SET LR5 CR0 ; SET LR11 LR2 ; SET LR7 CR0 ;;
    {{ num('LR6', group_rows) }}
{{ tag }}_groups:
    BLT.S LR11 LR15 {{ tag }}_start ;;
    SUB LR11 LR11 LR15 ; ADD LR5 LR5 LR6 ; BEQ CR0 CR0 {{ tag }}_groups ;;
{{ tag }}_start:
    SET LR10 LR11 ;;
    {{ num('LR12', width) }}
{{ tag }}_normalize:
    BLT.S LR10 {{ cr.full }}.H {{ tag }}_load ;;
    SUB LR10 LR10 {{ cr.full }}.H ; INC LR5 1 ; BEQ CR0 CR0 {{ tag }}_normalize ;;
{{ tag }}_load:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    ADDB LRD8 LR10 ;;
    MULT.VE LR0 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.RESHAPE LRD8 LRD6 7 ; DEC LR12 1 ;;
    ADDBI LRD6 1 ; BEQ LR12 CR0 {{ tag }}_done ;;
    ADD LR5 LR5 {{ cr.stride_rows }} ; ADD LR10 LR10 LR14 ; ADD LR11 LR11 LR14 ;;
    BLT.S LR11 LR15 {{ tag }}_normalize ;;
    SUB LR11 LR11 LR15 {% if pad %}; INC LR10 {{ pad }}{% endif %}; BEQ CR0 CR0 {{ tag }}_normalize ;;
{{ tag }}_done:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endmacro %}

{% macro sharpen(ds, offset) %}
    LD.MULT R0 {{ offset }} {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ qx }} {{ cr.gate }} {{ offset }} ;;
{% endmacro %}

{% macro compare(tag, ds, width) %}
    {{ gather(tag ~ '_positive', cr.gain, width) }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ wide }} {{ cr.gate }} LR0 ;;
    {{ sharpen(ds, 'LR0') }}
    {{ gather(tag ~ '_negative', cr.neg_gain, width) }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.ADD ; SET LR8 CR1 ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ wide }} {{ cr.gate }} LR8 ;;
    {{ sharpen(ds, 'LR8') }}
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ;;
{% endmacro %}

# Preserve the original arithmetic gate: two clamped differences and 1/6.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR8 CR1 ; SET LR5 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{ cr.inf_mask }}.L {{ qx }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR5 ;;
    {{ num('LR14', out0_d2 % span) }}
    {{ num('LR15', span) }}
batch:
    {{ num('LR4', out0_d2) }}
column:
    {{ num('LR3', hc) }}
chunk:
{% if ht != 128 and hc > 1 %}
    BEQ LR3 CR1 short_chunk ;;
{% endif %}
{% if ht == 128 or hc > 1 %}
    {{ compare('full', full, 128) }}
{% if ht != 128 %}
    BEQ CR0 CR0 next ;;
{% endif %}
{% endif %}
{% if ht != 128 %}
short_chunk:
    {{ compare('short', cr.tail ~ '.L', ht) }}
{% endif %}
next:
    INC LR1 1 ; DEC LR13 1 ; DEC LR3 1 ;;
    BEQ LR13 CR0 done ;;
    BEQ LR3 CR0 next_column ;;
    {{ num('LR12', 128 * out0_d2) }}
    ADD LR2 LR2 LR12 ; BEQ CR0 CR0 chunk ;;
next_column:
    {{ num('LR12', 128 * out0_d2 * (hc - 1)) }}
    SUB LR2 LR2 LR12 ; DEC LR4 1 ;;
    INC LR2 1 ; BNE LR4 CR0 column ;;
    {{ num('LR12', (out0_d1 - 1) * out0_d2) }}
    ADD LR2 LR2 LR12 ; BEQ CR0 CR0 batch ;;
done:
    HALT ;;
