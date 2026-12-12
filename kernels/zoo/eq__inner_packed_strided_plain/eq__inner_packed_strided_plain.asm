{% set span = in0_d2 * in0_d3 %}
{% set step = 8 if span % 8 == 0 and out0_d2 % 8 == 0 else 1 %}
{% set full = cr.full ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qy = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.inf_mask ~ '.H' %}

{% macro indices(lo, hi) %}
    SET {{ lo }} CR0 ; SET {{ hi }} CR0 ;;
{% if step == 8 %}
    INC {{ lo }} 3 ; INC {{ hi }} 7 ;;
{% for a, b in [(2,6),(1,5),(0,4)] %}
{% for bit in range(8) %}
    ADD {{ lo }} {{ lo }} {{ lo }} ; ADD {{ hi }} {{ hi }} {{ hi }} ;;
{% endfor %}
    INC {{ lo }} {{ a }} ; INC {{ hi }} {{ b }} ;;
{% endfor %}
{% endif %}
{% endmacro %}

# LR2/LR3 walk physical rows/lanes; LR4 counts logical values until padding.
{% macro gather(tag, gain, width) %}
    {{ indices('LR6', 'LR7') }}
    {{ indices('LR8', 'LR9') }}
    ADDB LRD6 LR3 ; SET LR5 CR0 ;;
{{ tag }}_load:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ tag }}_lanes:
    MULT.VE LR0 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.RESHAPE LRD6 LRD8 {{ 8-step }} ; INC LR3 {{ step }} ; DEC LR4 {{ step }} ; INC LR5 {{ step }} ;;
    BEQ LR4 CR0 {{ tag }}_group ; ADDBI LRD6 {{ step }} ; ADDBI LRD8 {{ step }} ;;
    BNE LR3 {{ cr.full }}.H {{ tag }}_check ;;
    ADDBI LRD6 -128 ; SET LR3 CR0 ; INC LR2 1 ; BNE LR5 {{ width }} {{ tag }}_load ;;
    BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_group:
    ADDBI LRD6 {{ -(span % 128 or 128) }} ; SET LR3 CR0 ; INC LR2 1 ;;
    SET LR4 LR13 ; BNE LR5 {{ width }} {{ tag }}_load ;;
    BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_check:
    BNE LR5 {{ width }} {{ tag }}_lanes ;;
{{ tag }}_done:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endmacro %}

{% macro sharpen(ds, offset) %}
    LD.MULT R0 {{ offset }} {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.boost }} 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ qx }} {{ cr.gate }} {{ offset }} ;;
{% endmacro %}

{% macro compare(tag, ds) %}
    SET LR10 LR2 ; SET LR11 LR3 ; SET LR12 LR4 ;;
    {{ gather(tag ~ '_positive', cr.gain, ds ~ '.H') }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ wide }} {{ cr.gate }} LR0 ;;
    {{ sharpen(ds, 'LR0') }}
    SET LR2 LR10 ; SET LR3 LR11 ; SET LR4 LR12 ;;
    {{ gather(tag ~ '_negative', cr.neg_gain, ds ~ '.H') }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.ADD ;;
    SET LR5 CR1 ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ wide }} {{ cr.gate }} LR5 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    {{ sharpen(ds, 'LR5') }}
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

# Materialize a six in the first lane from the +inf mask and relu6.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{ cr.inf_mask }}.L {{ qx }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR5 ;;
    SET LR3 CR0 ; SET LR4 LR13 ;;
row:
    SET LR15 CR0 ;;
{% set n = (out0_d2 - 1) // 128 %}
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}{% for bit in range(7) %}    ADD LR15 LR15 LR15 ;;
{% endfor %}{% endif %}
{% if (n // (2 ** shift)) % 128 %}    INC LR15 {{ (n // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
    BEQ LR15 CR0 tail ;;
chunk:
    {{ compare('full', cr.full) }}
    DEC LR15 1 ;;
    BNE LR15 CR0 chunk ;;
tail:
    {{ compare('tail', cr.tail) }}
    BLT.S LR1 LR14 row ;;
    HALT ;;
