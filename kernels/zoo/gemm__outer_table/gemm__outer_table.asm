{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro mac(op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro wide_gate() %}
    {% set sq = cr.store_ds ~ '.H' %}
    # Split the lower-clamped input, retaining the residuals for the product.
    SET LR11 CR0 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR0 ;;
{% for i in range(2) %}
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR11 ;;
{% endfor %}
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ; DEC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; SET LR4 CR1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    # -(clip(x,-3,3) + 3), with residual before scaling.
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR11 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ; DEC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR11 ;;
    DEC LR11 1 ;;
{% for digit in range(2) %}
    {% if digit %}INC LR11 1 ;;{% endif %}
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    {% for i in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD{{ '.FIRST' if loop.first and digit == 0 else '' }} {% if not loop.last %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
    {% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR9 ; SET LR8 CR0 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR4 CR0{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% if k > 1 %}
tap:
{% for digit in range(4) %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endfor %}
{% if k <= 128 %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; INC LR8 1 ; BLT.S LR8 LR7 tap') }}
{% else %}
    {{ mac(extra='; INC.MODP2 LR8 CR1 7 ; INC LR4 1') }}
    BNE LR8 CR0 same_chunk ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
same_chunk:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; BLT.S LR4 LR7 tap ;;
{% endif %}
{% endif %}
{% for digit in range(4) %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endfor %}
    {{ mac(extra='; LD.MULT R0 LR0 ' ~ cr.neg) }}
{% if act_out0 == 'hardsigmoid' %}
    SET LR4 CR1 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    INC LR4 2 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% endif %}
{% if act_out0 == 'hardswish' %}
    BEQ {{ oq }} {{ cr.store_ds }}.H wide_activation ;;
{% endif %}
    BEQ LR6 {{ cr.weight_end }} last_tile ;;
    ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
advance:
    INC LR3 1 ; ADD LR9 LR9 {{ cr.pitch }} ; INC LR2 1 ;;
    BLT.S LR2 LR12 pixel ;;
    SET LR2 CR0 ; INC LR15 1 ;;
    INC LR10 1 ;;
{% for i in range((k + 127)//128 - 1) %}
    INC LR10 1 ;;
{% endfor %}
    SET LR9 LR10 ; BLT.S LR15 LR13 pixel ;;
    SET LR15 CR0 ;;
    # At the end of a spatial plane LR9 had advanced a full plane
    # from the last column. Recover that address for the next batch.
    ADD LR10 LR10 LR1 ;;
    SET LR9 LR10 ;;
    BLT.S LR9 LR14 pixel ;;
    HALT ;;
{% if act_out0 == 'hardswish' %}
wide_activation:
    {{ wide_gate() }}
    BEQ LR6 {{ cr.weight_end }} wide_last_tile ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
wide_last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
    B advance ;;
{% endif %}
