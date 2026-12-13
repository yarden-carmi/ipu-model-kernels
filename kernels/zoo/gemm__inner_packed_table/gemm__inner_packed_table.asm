{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = 4 if in0_d3 <= 32 else 1 %}
{% set x_rows = (in0_d3 + 127) // 128 %}
{% set batch_delta = in0_d1 * ((in0_d2 + pack - 1) // pack) * x_rows - x_rows + 1 %}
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
    SET LR1 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR1 ; ADD LR8 LR3 LR15 ;;
{% if in0_d3 > 128 %}
    INC.MODP2 LR8 CR0 7 ;;
{% endif %}
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR4 LR7{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
tap:
{% for digit in range(4) %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1' ~ (' ; BEQ LR4 CR0 last_tap' if loop.last else '')) }}
{% endfor %}
    {{ mac(extra='; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR4 1') }}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; B tap ;;
last_tap:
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
    ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR9 ;;
advance:
    INC LR9 1 ; INC LR2 1 ;;
    BEQ LR2 LR12 next_x ;;
{% if pack == 4 %}
    INC LR3 {{in0_d3}} ;;
    SET LR4 CR0 ;;
    INC LR4 {{4 * in0_d3}} ;;
    BNE LR3 LR4 pixel ;;
    SET LR3 CR0 ;;
{% endif %}
{% if in0_d3 <= 128 %}
    INC LR1 1 ; B pixel ;;
{% else %}
    {% for i in range(((in0_d3 + 127)//128 + 254)//255) %}
    INC LR1 {{[(in0_d3 + 127)//128 - 255*i, 255]|min}} ;;
    {% endfor %}
    B pixel ;;
{% endif %}
next_x:
    SET LR2 CR0 ; SET LR3 CR0 ; INC LR15 1 ;;
    BEQ LR15 LR13 next_batch ;;
{% if in0_d3 > 128 %}
    SET LR4 LR15 ;;
    INC.MODP2 LR4 CR0 7 ;;
    BNE LR4 CR0 x_ready ;;
    INC LR10 1 ;;
x_ready:
{% endif %}
    SET LR1 LR10 ; B pixel ;;
next_batch:
    SET LR15 CR0 ; SET LR4 CR0 ;;
    {# Build the row delta without truncating either address to a CR half. #}
{% for bit in range(batch_delta.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD LR4 LR4 LR4 ;;{% endif %}
    {% if (batch_delta // 2**bit) % 2 %}INC LR4 1 ;;{% endif %}
{% endfor %}
    ADD LR10 LR10 LR4 ;;
    SET LR1 LR10 ; BNE LR10 LR14 pixel ;;
    HALT ;;
    HALT ;;
{% if act_out0 == 'hardswish' %}
wide_activation:
    {{ wide_gate() }}
    BEQ LR6 {{ cr.weight_end }} wide_last_tile ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; B tile ;;
wide_last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR9 ;;
    B advance ;;
{% endif %}
