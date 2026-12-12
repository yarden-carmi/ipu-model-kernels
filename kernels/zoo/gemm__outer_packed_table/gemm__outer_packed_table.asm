{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set fn = 'identity' if act_out0 == 'hardswish' else 'generic' %}
{% set horizontal = (in0_d1 + 127) // 128 %}
{% if m == 1 %}
{% macro number(r, n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1, -1, -1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR4 CR0 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    {{ number('LR9', (n + 127) // 128) }}
group_single:
    SET LR1 CR0 ;;
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
{% macro taps_single(label, count) %}
    {{ number('LR8', count // 2) }}
{% if count // 2 %}
tap_single_{{label}}:
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR1 1 ; DEC LR8 1 ; BNE LR8 CR1 tap_single_{{label}} ;;
{% endif %}
{% if count % 2 %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
{% if k // 128 %}
    {{ number('LR6', k // 128) }}
chunk_single:
    {{ taps_single('full', 128) }}
    DEC LR6 1 ;; BNE LR6 CR0 chunk_single ;;
{% endif %}
{% if k % 128 %}
    {{ taps_single('tail', k % 128) }}
{% endif %}
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR2 1 ; INC LR3 1 ;;
{% if n % 128 %}
    {{ number('LR6', (n + 127) // 128 - 1) }}
    BNE LR4 LR6 store_full_single ;;
    ACTIVATE.QUANTIZE {{fn}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;;
    B stored_single ;;
store_full_single:
{% endif %}
    ACTIVATE.QUANTIZE {{fn}} {{ds}} {{oq}} {{cr.out0}} LR3 ;;
stored_single:
    INC LR4 1 ;;
    BLT.S LR4 LR9 group_single ;;
    HALT ;;
{% else %}
{% macro reset_horizontal() %}
    SET LR15 CR0 ;;
{% for i in range((horizontal - 2) // 255 + 1) %}
    INC LR15 {{ [255, horizontal - 1 - i * 255]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro channel_chunk(label, count) %}
    SET LR13 CR0 ;;
{% if count > 1 %}
    INC LR13 {{ count - 1 }} ;;
{% endif %}
{% for digit in range(2) %}
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR11 LR1 ; SET LR8 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; INC LR8 1 ; INC LR6 1 ;;
{% if count > 1 %}
tap_{{ label }}_{{ digit }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR11 LR11 {{ cr.plane }} ; INC LR8 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; BLT.S LR8 LR13 tap_{{ label }}_{{ digit }} ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; DEC LR3 1 ;;
batch:
    SET LR5 CR0 ; SET LR2 CR0 ;;
    INC LR5 6 ;;
tile:
    SET LR10 LR9 ; SET LR4 CR0 ;;
{% if horizontal > 1 %}
    {{ reset_horizontal() }}
{% endif %}
pixel:
    SET LR6 LR5 ; SET LR1 LR10 ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% if k // 127 %}
full_chunk:
    {{ channel_chunk('full', 127) }}
{% if k // 127 > 1 or k % 127 %}
    ADD LR1 LR11 {{ cr.plane }} ; INC LR7 1 ;;
{% endif %}
{% if k // 127 > 1 %}
    SET LR13 CR0 ;;
    INC LR13 {{ k // 127 }} ;;
    BLT.S LR7 LR13 full_chunk ;;
{% endif %}
{% endif %}
{% if k % 127 %}
    {{ channel_chunk('tail', k % 127) }}
{% endif %}
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR0 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    SET LR7 CR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% elif act_out0 == 'hardswish' %}
    SET LR7 CR0 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    SET LR7 CR0 ;;
    INC LR7 255 ;;
    ADD LR7 LR7 LR7 ;;
    ADD LR7 LR7 LR7 ;;
    INC LR7 2 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_samples ;;
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
{% endif %}
    BEQ LR4 {{ cr.last_group }} last_group ;;
{% if horizontal > 1 %}
    BEQ LR15 CR0 horizontal_tail ;;
    DEC LR15 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.body }}.L {{ oq }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; INC LR10 1 ; B pixel ;;
{% if horizontal > 1 %}
horizontal_tail:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; INC LR10 1 ;;
    {{ reset_horizontal() }}
    B pixel ;;
{% endif %}
last_group:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ;;
    SET LR5 LR6 ;;
    BLT.S LR2 {{ cr.n }} tile ;;
    INC LR12 1 ; ADD LR9 LR9 LR14 ;;
    BLT.S LR12 {{ cr.in0_d0 }} batch ;;
    HALT ;;
{% endif %}
