{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set sq = cr.group_tail ~ '.H' %}
{% set group_rows = 2 * ((9 * out0_d3 + 255) // 256) %}
{% set groups = (out0_d2 + 8) // 9 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(30, -1, -1) if value // (2 ** bit) % 2 or value >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if value // (2 ** bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') -%}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }}
{%- endmacro %}
{% macro mac(scalar, op='ACC.ADD', offset='LR8') -%}
    MULT.RC.VE {{ offset }} {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro advance(width, label) %}
    INC LR2 {{ width }} ;;
    BLT.S LR2 LR11 {{ label }}_advanced ;;
    DEC LR2 128 ; INC LR1 1 ;;
{{ label }}_advanced:
{% endmacro %}
{% macro scratch(fn, valid) -%}
    ACTIVATE.QUANTIZE {{ fn }} {{ valid }} {{ sq }} {{ cr.activated }} LR10
{%- endmacro %}
{% macro samples(valid, start, label) %}
    SET LR9 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    {% if start %}INC LR10 {{ start }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.control }} ; {{ scratch('generic', valid) }} ;;
    SET LR9 CR0 ;;
    INC LR9 126 ;;
{{ label }}_samples:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR10 1 ; {{ scratch('generic', valid) }} ; DEC LR9 1 ; BLT.S CR0 LR9 {{ label }}_samples ;;
{% endmacro %}
{% macro combine(valid, label) %}
    {# Replace the table's near-zero staircase with the local SiLU series. #}
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    INC LR10 128 ;;
    SET LR9 CR0 ;;
    INC LR9 4 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; {{ scratch('identity', valid) }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; {{ scratch('identity', valid) }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ; {{ scratch('identity', valid) }} ;;
    {{ samples(valid, 128, label ~ '_clipped') }}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 3 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    SET LR9 CR0 ;;
    INC LR9 127 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
{{ label }}_add:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ; DEC LR9 1 ; BLT.S CR1 LR9 {{ label }}_add ;;
    INC LR9 128 ;;
{{ label }}_sub:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ; DEC LR9 1 ; BLT.S CR1 LR9 {{ label }}_sub ;;
    MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
    {# Scale c by 1/2 for the square, retaining the accumulated correction. #}
    INC LR10 1 ; {{ scratch('identity', valid) }} ;;
    MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; {{ scratch('identity', valid) }} ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; {{ store('identity', valid) }} ; INC LR3 1 ;;
{% endmacro %}
{% macro dot(width, valid, label) %}
    SET LR15 CR0 ;;
{{ label }}_pass:
    SET LR5 LR4 ; SET LR7 LR1 ; SET LR8 LR2 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST', 'LR0') }} ; SET LR10 CR0 ;;
    {# Stream 128 coefficients at a time. R0 is the coarse row, R1 its residual. #}
{% for chunk in range((k + 127) // 128) %}
    {% set taps = [128, k-128*chunk] | min %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    INC LR5 1 ; LD.MULT R1 LR5 {{ cr.w }} ; SET LR6 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ taps }} ;;
{{ label }}_tap_{{ chunk }}:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    {% if width > 1 %}
    SET LR9 LR8 ;;
    INC LR9 {{ width - 1 }} ;;
    BLT.S LR9 LR11 {{ label }}_loaded_{{ chunk }} ;;
    SET LR9 LR7 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
{{ label }}_loaded_{{ chunk }}:
    {% endif %}
    {{ mac('LR6') }} ;;
    {{ mac('LR6') }} ; INC LR6 128 {% if m // 128 %}; INC LR7 {{ m // 128 }}{% endif %} ;;
    DEC LR6 127 {% if m % 128 %}; INC LR8 {{ m % 128 }}{% endif %} ;;
    {% if m % 128 %}
    BLT.S LR8 LR11 {{ label }}_step_{{ chunk }} ;;
    DEC LR8 128 ; INC LR7 1 ;;
{{ label }}_step_{{ chunk }}:
    {% endif %}
    BLT.S LR6 LR10 {{ label }}_tap_{{ chunk }} ;;
{% endfor %}
    {# The first pass serves the LUT. The second clips the original FP32 sum
       before quantizing it, so large negative lanes do not hide small lanes. #}
    BNE LR15 CR0 {{ label }}_combine ;;
    {{ samples(valid, 0, label ~ '_raw') }}
    SET LR15 CR1 ; B {{ label }}_pass ;;
{{ label }}_combine:
    {{ combine(valid, label) }}
    {{ advance(width, label) }}
{% endmacro %}
{% macro group(height, tail, label) %}
    {% set size = height * out0_d3 %}
    {% set full_rows = (size - 1) // 128 %}
    {% if full_rows %}
    SET LR13 CR0 ;;
    INC LR13 {{ full_rows }} ;;
{{ label }}_full:
    {{ dot(128, ds, label ~ '_body') }}
    DEC LR13 1 ; BLT.S CR1 LR13 {{ label }}_full ;;
    {% endif %}
    {{ dot((size-1)%128+1, tail, label ~ '_tail') }}
    {% if group_rows > full_rows+1 %}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
    SET LR13 CR0 ;;
    INC LR13 {{ group_rows-full_rows-1 }} ;;
{{ label }}_pad:
    {{ store('identity', cr.full ~ '.H') }} ; INC LR3 1 ; DEC LR13 1 ; BLT.S CR1 LR13 {{ label }}_pad ;;
    {% endif %}
{% endmacro %}
{% macro copy_group(height, tail, label) %}
    {% set size = height * out0_d3 %}
    {% set full = (size - 1) // 128 %}
    {% if full %}
    {{ number('LR13', full) }}
{{ label }}_full:
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ store('identity', ds) }} ; INC LR3 1 ; DEC LR13 1 ; BLT.S CR1 LR13 {{ label }}_full ;;
    {% endif %}
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ store('identity', tail) }} ; INC LR3 1 ;;
    {% if group_rows > full+1 %}
    INC LR15 {{ group_rows-full-1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
    {{ number('LR13', group_rows-full-1) }}
{{ label }}_pad:
    {{ store('identity', cr.full ~ '.H') }} ; INC LR3 1 ; DEC LR13 1 ; BLT.S CR1 LR13 {{ label }}_pad ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR15 CR0 ; SET LR12 CR0 ;;
    DEC LR3 1 ; DEC LR15 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
batch:
    SET LR4 CR0 ;;
    SET LR15 CR0 ; SET LR10 LR12 ;;
    DEC LR15 1 ;;
    {% if out0_d0 > 1 %}
    {{ number('LR9', in1_d1 * groups * group_rows) }}
    BEQ LR10 CR0 batch_copy_ready ;;
batch_copy_origin:
    ADD LR15 LR15 LR9 ; DEC LR10 1 ; BLT.S CR1 LR10 batch_copy_origin ;;
batch_copy_ready:
    {% endif %}
    {{ number('LR5', in1_d1) }}
copy_channel:
{% if groups > 1 %}
    {{ number('LR14', groups-1) }}
copy_group:
    {{ copy_group(9, cr.group_tail ~ '.L', 'copy_interior') }}
    DEC LR14 1 ; BLT.S CR1 LR14 copy_group ;;
{% endif %}
    {{ copy_group((out0_d2-1)%9+1, cr.plane_tail ~ '.L', 'copy_final') }}
    DEC LR5 1 ; BLT.S CR1 LR5 copy_channel ;;
    SET LR6 CR0 ;;
channel:
    {# LR12 counts completed batches; derive the batch's linear input origin. #}
    {{ number('LR10', (k*m+127)//128) }}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR14 LR12 ;;
    BEQ LR14 CR0 origin_ready ;;
origin:
    ADD LR1 LR1 LR10 ; DEC LR14 1 ; BLT.S CR1 LR14 origin ;;
origin_ready:
{% if groups > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ groups - 1 }} ;;
full_group:
    {{ group(9, cr.group_tail ~ '.L', 'interior') }}
    DEC LR14 1 ; BLT.S CR1 LR14 full_group ;;
{% endif %}
    {{ group((out0_d2-1)%9+1, cr.plane_tail ~ '.L', 'final') }}
    SET LR4 LR5 ;;
    INC LR4 1 ;;
    {{ number('LR6', n*(1+2*((k+127)//128))) }}
    BLT.S LR4 LR6 channel ;;
    INC LR12 1 ; SET LR6 CR0 ;;
    INC LR6 {{ out0_d0 }} ;;
    BLT.S LR12 LR6 batch ;;
    HALT ;;
