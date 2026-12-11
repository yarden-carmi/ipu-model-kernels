{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set sq = cr.group_tail ~ '.H' %}
{% set group_rows = (4 * in0_d1 + 127) // 128 %}
{% set span = group_rows * ((in0_d2 + 3) // 4) %}
{% set tiles = (out0_d1 + 127) // 128 %}
{% set prefix = in1_d1 // 128 %}
{% set rolling = k % 4 == 0 and m % 4 == 0 and k * group_rows // 4 < 256 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% if value < 256 %}
    {% if value %}INC {{ reg }} {{ value }} ;;{% endif %}
    {% else %}
    {% for bit in range(30, -1, -1) if value // (2 ** bit) % 2 or value >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if value // (2 ** bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') -%}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }}
{%- endmacro %}
{% macro mac(scalar, op='ACC.ADD', offset='LR8') -%}
    MULT.RC.VE {{ offset }} {{ scalar }} 1 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro scratch(fn, valid) -%}
    ACTIVATE.QUANTIZE {{ fn }} {{ valid }} {{ sq }} {{ cr.activated }} LR10
{%- endmacro %}
{% macro samples(valid, start, label) %}
    SET LR9 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    {% if start %}INC LR10 {{ start }} ;;{% endif %}
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.control }} ; {{ scratch('generic', valid) }} ;;
    SET LR9 CR0 ;;
    INC LR9 126 ;;
{{ label }}_samples:
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR10 1 ; {{ scratch('generic', valid) }} ; DEC LR9 1 ; BLT.S CR0 LR9 {{ label }}_samples ;;
{% endmacro %}
{% macro combine(valid, label) %}
    {# Replace the table's near-zero staircase with the local SiLU series. #}
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    INC LR10 128 ;;
    SET LR9 CR0 ;;
    INC LR9 4 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; {{ scratch('identity', valid) }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 1 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; {{ scratch('identity', valid) }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 1 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ; {{ scratch('identity', valid) }} ;;
    {{ samples(valid, 128, label ~ '_clipped') }}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 3 ; LD.MULT R0 LR9 {{ cr.control }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    SET LR9 CR0 ;;
    INC LR9 127 ;;
    MULT.RC.VE LR0 LR0 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
{{ label }}_add:
    MULT.RC.VE LR0 LR0 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ; DEC LR9 1 ; BLT.S CR1 LR9 {{ label }}_add ;;
    INC LR9 128 ;;
{{ label }}_sub:
    MULT.RC.VE LR0 LR0 1 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ; DEC LR9 1 ; BLT.S CR1 LR9 {{ label }}_sub ;;
    {{ number('LR11', 128) }}
    MULT.RC.VE LR0 LR11 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
    {# Scale c by 1/2 for the square, retaining the accumulated correction. #}
    INC LR10 1 ; {{ scratch('identity', valid) }} ;;
    MULT.RC.VE LR0 LR11 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; {{ scratch('identity', valid) }} ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VE LR0 CR1 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.activated }} LR0 ;;
    MULT.RC.VS LR0 1 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR12 1 ; DEC LR13 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    LD.MASK LR0 {{ cr.mask }} ;;
    {{ number('LR9', 5) }}
    LD.MULT R1 LR9 {{ cr.control }} ;;
pixel:
{% if prefix %}
    {{ number('LR6', prefix) }}
copy:
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 1 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ store('identity', ds, cr.out0, 'LR12') }} ; INC LR12 1 ; DEC LR6 1 ; BLT.S CR1 LR6 copy ;;
{% endif %}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
tile:
    SET LR15 CR0 ;;
pass:
    SET LR5 LR14 ; SET LR1 LR7 ; SET LR2 LR8 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 CR0 ; INC LR5 1 ; SET LR6 CR0 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST', 'LR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    {{ mac('CR1', 'ACC.ADD', 'LR0') }} ;;
    {{ number('LR10', span) }}
{% if rolling %}
    {# Seed the packed-group row once. Subsequent taps step it by the
       quotient of the view stride and correct it only on a wrap. #}
    SET LR4 LR2 ;;
    {{ number('LR9', 4) }}
    BLT.S LR4 LR9 origin_check ;;
seed_group:
    DEC LR4 4 ; INC LR3 {{ group_rows }} ;;
    BGE.S LR4 LR9 seed_group ;;
origin_check:
{% endif %}
    BLT.S LR1 {{ cr.plane_tail }}.H tap ;;
origin:
    SUB LR1 LR1 {{ cr.plane_tail }}.H ; ADD LR3 LR3 LR10 ;;
    BGE.S LR1 {{ cr.plane_tail }}.H origin ;;
tap:
    {# The view's flat address is k*b_flat+t. Convert it to [a,b,t]
       and address the packed group (a,t//4), then slot (t%4,b). #}
    SET LR11 LR3 ; SET LR4 LR2 ;;
{% if rolling %}
    INC.MODP2 LR4 CR0 2 ;;
{% else %}
{% for bit in range(11, 1, -1) if 2**bit < in0_d2 %}
    {% set delta = group_rows * 2**(bit-2) %}
    {{ number('LR9', 2**bit) }}
    BLT.S LR4 LR9 group_{{ bit }} ;;
    {% if delta < 256 %}
    SUB LR4 LR4 LR9 ; INC LR11 {{ delta }} ;;
    {% else %}
    SUB LR4 LR4 LR9 ;;
    {{ number('LR9', delta) }}
    ADD LR11 LR11 LR9 ;;
    {% endif %}
group_{{ bit }}:
{% endfor %}
{% endif %}
{% if in0_d1 % 128 == 0 and in0_d1 < 16384 %}
    BGE.S CR1 LR4 slot_bit ;;
    DEC LR4 2 ; INC LR11 {{ in0_d1 // 64 }} ;;
slot_bit:
    BEQ LR4 CR0 slot_element ;;
    INC LR11 {{ in0_d1 // 128 }} ;;
slot_element:
    SET LR4 LR1 ;;
{% elif in0_d1 == 64 %}
    BGE.S CR1 LR4 slot_bit ;;
    DEC LR4 2 ; INC LR11 1 ;;
slot_bit:
    SET LR9 LR1 ; BEQ LR4 CR0 slot_element ;;
    INC LR9 64 ;;
slot_element:
    SET LR4 LR9 ;;
{% else %}
    SET LR9 LR1 ; BGE.S CR1 LR4 slot_bit ;;
    DEC LR4 2 ; ADD LR9 LR9 {{ cr.plane_tail }}.H ;;
    ADD LR9 LR9 {{ cr.plane_tail }}.H ;;
slot_bit:
    BEQ LR4 CR0 slot_element ;;
    ADD LR9 LR9 {{ cr.plane_tail }}.H ;;
slot_element:
    SET LR4 LR9 ;;
{% endif %}
{% if in0_d1 > 128 or (in0_d1 > 32 and in0_d1 != 64 and in0_d1 != 128) %}
    {{ number('LR9', 128) }}
    BLT.S LR4 LR9 addr_ready ;;
row:
    DEC LR4 128 ; INC LR11 1 ;;
    BGE.S LR4 LR9 row ;;
addr_ready:
{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    {{ mac('LR4', 'ACC.ADD', 'LR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    {{ mac('LR4', 'ACC.ADD', 'LR0') }} ; INC LR6 1 ;;
    BGE.S LR6 {{ cr.full }}.H dot_end ;;
    {% if m // k %}
    {{ number('LR9', m // k) }}
    ADD LR1 LR1 LR9 ;;
    {% endif %}
    {% if m % k %}
    {{ number('LR9', m % k) }}
    ADD LR2 LR2 LR9 {% if rolling %}; INC LR3 {{ (m % k) * group_rows // 4 }}{% endif %} ;;
    BLT.S LR2 {{ cr.full }}.H b_ready ;;
    SUB LR2 LR2 {{ cr.full }}.H ; INC LR1 1 {% if rolling %}; DEC LR3 {{ k * group_rows // 4 }}{% endif %} ;;
b_ready:
    {% endif %}
    BLT.S LR1 {{ cr.plane_tail }}.H tap ;;
    B origin ;;
dot_end:
    BNE LR15 CR0 combine_result ;;
    {{ samples(ds, 0, 'raw') }}
    SET LR15 CR1 ; B pass ;;
combine_result:
    {{ combine(ds, 'result') }}
{% if in1_d1 % 128 %}
    BGE.S LR14 CR0 no_prefix ;;
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ; INC LR13 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
no_prefix:
{% endif %}
{% if tiles-prefix > 1 %}
    {{ number('LR11', (tiles-prefix)*(2+2*k)-1) }}
    BGE.S LR5 LR11 last_tile ;;
    {{ store('identity', ds, cr.out0, 'LR12') }} ; INC LR12 1 ; SET LR14 LR5 ; B tile ;;
last_tile:
{% endif %}
    {{ store('identity', cr.plane_tail ~ '.L', cr.out0, 'LR12') }} ; INC LR12 1 ;;
    {{ number('LR11', out0_d0*m*tiles-1) }}
    BGE.S LR12 LR11 finished ;;
{% if out0_d0 > 1 and k > 1 %}
    {# At a batch boundary, advance past the other k-1 channels. #}
    {{ number('LR11', m*tiles) }}
    SET LR9 LR12 ;;
    INC LR9 1 ;;
batch_mod:
    SUB LR9 LR9 LR11 ;;
    BGE.S LR9 LR11 batch_mod ;;
    BNE LR9 CR0 next_pixel ;;
    {{ number('LR9', ((k-1)*m)//k) }}
    ADD LR7 LR7 LR9 ;;
    {{ number('LR9', ((k-1)*m)%k) }}
    ADD LR8 LR8 LR9 ;;
    BLT.S LR8 {{ cr.full }}.H next_pixel ;;
    SUB LR8 LR8 {{ cr.full }}.H ; INC LR7 1 ;;
next_pixel:
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.full }}.H pixel ;;
    SET LR8 CR0 ; INC LR7 1 ; B pixel ;;
finished:
    HALT ;;
