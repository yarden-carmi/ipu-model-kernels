{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [1, 128 // in0_d3]|max %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set pitch = ((in0_d2 + pack - 1) // pack) * chunks %}
{% set digits = 3 if 1 < in0_d3 <= 16 else 2 %}
{% set taps = 128 %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% if false %}
{% macro scatter_step() %}
{% if col_step != tiles %}
{% if col_step - tiles <= 255 %}
    INC LR3 {{col_step - tiles}} ; INC LR14 1 ;;
{% else %}
    {{number('LR1', col_step - tiles)}}
    ADD LR3 LR3 LR1 ; INC LR14 1 ;;
{% endif %}
    {{number('LR1', out0_d3)}}
    BNE LR14 LR1 scatter_done ;;
    SET LR14 CR0 ;;
    {{number('LR1', col_step * out0_d3 - tiles)}}
    SUB LR3 LR3 LR1 ;;
scatter_done:
{% endif %}
{% endmacro %}
{% macro mac(op='ACC.ADD', extra='', slot='LR0') %}
    MULT.RC.VE {{ slot }} LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if fast %}
{% if not compact %}
    {# Keep the preactivation and sample sum at fixed scratch offsets. #}
    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 3 ; INC LR5 9 ; INC LR15 10 ;;
{% endif %}
{% if short %}
    DEC LR3 1 {% if not compact %}; DEC LR12 1{% endif %} ;;
{% endif %}
{% if not compact %}
    LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR10 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.b }} LR0 ;;
{% if compact %}
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    INC LR5 128 ; INC LR2 128 ; SET LR1 CR0 ;;
    INC LR2 128 ; INC LR7 128 ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR5 ;;
    INC LR7 128 ; INC LR1 2 ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR2 ;;
    INC LR7 128 ; INC LR1 2 ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR7 ;;
column:
    SET LR9 CR0 ; SET LR8 LR14 ; SET LR12 LR14 ;;
    INC LR12 {{(pack - 1) * in0_d3}} ;;
    {{number('LR13', in0_d2 // pack - 1)}}
{% endif %}
{% else %}
{% if act_out0 == 'hardswish' %}
{% if 1 < in0_d3 <= 16 %}
    BNE {{oq}} {{cr.tail}}.H short_lut ;;
    INC LR15 24 ; INC LR10 254 ;;
    INC LR10 254 ;;
short_lut:
{% endif %}
    SET LR1 LR15 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR1 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endif %}
{% endif %}
pixel:
{% if fast %}
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if i < 2 %}{{ 'SET LR6 CR1 ; SET LR11 LR9 ;' if i == 0 else 'INC LR6 1 ;' }} LD.MULT.CYCLIC LR6 {{ cr.b }} LR0 {% else %} LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR6 CR0 {% if not compact %}; SET LR7 CR0{% endif %} {% endif %} ;;
{% endfor %}
    {# The tap's first load advances from the current high row to its low row. #}
{% if not compact %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% endif %}
{% else %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR9 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR7 CR0{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% endif %}
{% if compact %}
{% for i in range(k - 1) %}
    {{ mac(extra='; INC LR6 1 ; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0', slot=['LR5','LR2','LR7'][i] if i < 3 else 'LR0') }}
    {{ mac(extra='; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; LD.MULT R0 LR11 ' ~ cr.in0 ~ ' ; INC LR6 1') }}
{% if i >= 2 %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% endif %}
{% endfor %}
{% else %}
{% for i in range((k + 253)//255) %}
    DEC LR7 {{ [255, k - 1 - 255*i]|min }} ;;
{% endfor %}
tap:
{% if extra_digit %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endif %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR7 1' ~ (' ; BEQ LR7 CR0 final_tap' if k > 1 else '')) }}
{% if k > 1 %}
    {{ mac(extra='; LD.MULT R0 LR11 ' ~ cr.in0) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; B tap ;;
final_tap:
{% endif %}
{% endif %}
{% if fast %}
{% if compact %}
    {# Clamp the negative identity tail before applying the hardswish LUT.
       Positive overflow already has the correct identity behavior. #}
    {{ mac(extra='; INC LR6 1 ; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0', slot='LR7' if k == 3 else 'LR0') }}
    {{ mac(extra='; LD.MULT R0 LR0 ' ~ cr.neg) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR0 {{ cr.b }} LR0 ; INC LR8 {{in0_d3}} ; BLT.S LR8 LR12 pixel ;;
    SET LR8 LR14 ; INC LR9 1 ; DEC LR13 1 ; BNE LR13 CR0 pixel ;;
    INC LR14 1 ;;
    {{number('LR1', in0_d3)}}
    BLT.S LR14 LR1 column ;;
    B next_batch ;;
{% else %}
    {{ mac(extra='; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ cr.full ~ '.H ' ~ cr.tmp ~ ' LR5 ; LD.MULT R0 LR0 ' ~ cr.neg ~ ' ; SET LR4 CR0') }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 5 ; SET LR1 CR0 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% for i in range(sample_count - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% if short and loop.last %}; LD.MULT R0 LR10 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% if not short %}
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
{% endif %}
    SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% for i in range(sample_count) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% else %}ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR15 ; INC LR4 4 ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR5 {% if short %}; LD.MULT R0 LR15 {{ cr.tmp }}{% endif %} ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
{% if not short %}
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR0 {{ cr.b }} LR0 ; INC LR2 1 ; INC LR8 1 ;;
    INC LR3 1 ;;
    {{scatter_step()}}
    BEQ LR2 LR13 next_batch ;;
{% if not short %}
    BNE LR8 LR12 pixel ;;
{% else %}
    BLT.S LR8 LR12 pixel ;;
{% endif %}
    SET LR8 CR0 ; INC LR9 1 ; B pixel ;;
{% endif %}
{% else %}
    {{ mac() }}
{% endif %}
{% endif %}

{# Keep each channel plane packed. One cyclic row holds all weight digits
   for a chunk; R0 streams the corresponding spatial rows, one ahead. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR15 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    {{number('LR14', in0_d0)}}
batch:
    SET LR5 CR0 ;;
channel:
    SET LR9 LR2 ;;
    {{number('LR12', pitch)}}
{% if chunks > 1 %}
    {{number('LR13', chunks)}}
{% endif %}
group:
    ADD LR6 LR5 LR5 ; SET LR11 LR9 ;;
    ADD LR6 LR6 LR5 ;;
{% for i in range(3) %}
    LD.MULT R0 LR6 {{cr.b}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR6 1 ;;
{% endfor %}
    {% set stride = ((k + taps - 1) // taps) * digits %}
    SET LR4 LR5 ; SET LR6 CR0 ;;
{% for bit in range(stride.bit_length() - 1, -1, -1) %}
    {% if not loop.first %} ADD LR6 LR6 LR6 ;; {% endif %}
    {% if (stride // 2**bit) % 2 %} ADD LR6 LR6 LR4 ;; {% endif %}
{% endfor %}
{% macro dot_chunk(width, tag, repeat=false) %}
{% if width == 2 %} SET LR4 CR0 ;; DEC LR4 1 ;;
{% else %} {{number('LR4', [0, width - 3]|max)}} {% endif %}
chunk_{{tag}}:
    LD.MULT R0 LR6 {{cr.w}} ; SET LR8 CR0 ;;
    ADD LR11 LR11 {{cr.pitch}} ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; DEC LR8 1 ; INC LR6 1 ;;
{% if width > 1 %}
tap_{{tag}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; ADD LR11 LR11 {{cr.pitch}} ; INC LR8 1 ; BLT.S LR8 LR4 tap_{{tag}} ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR8 1 {% if repeat %}; DEC LR7 1 ; BNE LR7 CR1 chunk_{{tag}}{% endif %} ;;
{% endmacro %}
{% for digit in range(digits) %}
    SUB LR11 LR9 {{cr.pitch}} ;;
    {% if (k - 1) // taps %}
    {{number('LR7', (k - 1) // taps)}}
    {{dot_chunk(taps, 'full' ~ digit, true)}}
    {% endif %}
    {{dot_chunk((k - 1) % taps + 1, 'last' ~ digit)}}
{% endfor %}

{# Apply the starting kernel's shifted LUT sampling to the packed vector. #}
{% if act_out0 == 'silu' %}
    SET LR4 CR0 ;; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% for i in range(15) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endfor %}
    SET LR4 CR0 ;; INC LR4 23 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(16) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% elif act_out0 == 'hardswish' and false %}
    SET LR1 LR10 ;; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    SET LR4 LR15 ; SET LR1 CR0 ;; INC LR4 5 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    SET LR7 LR10 ;; DEC LR7 2 ;;
    {# LR10 is the sample count; fold supplies the matching step and reciprocal. #}
sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% if 1 < in0_d3 <= 16 %}
    BEQ LR15 CR0 ordinary_sum ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
precise_sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 precise_sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; B average_done ;;
ordinary_sum:
{% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_samples ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    SET LR1 LR10 ;; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ; SET LR4 CR0 ;; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR4 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% if 1 < in0_d3 <= 16 %}
average_done:
{% endif %}
{% elif act_out0 == 'hardswish' and m == 1 %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
{% elif act_out0 == 'hardswish' %}
    {% set q = cr.tail ~ '.H' %}
    {% set e1 = oq %}
    {# Two components preserve the small arguments that fall between LUT bins. #}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR0 ;;
    SET LR1 CR1 ; ACTIVATE.QUANTIZE generic {{ds}} {{e1}} {{cr.tmp}} LR1 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ; INC LR1 1 ; LD.MULT R0 LR0 {{cr.refine}} ;;
    SET LR4 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE relu6 {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ; INC LR4 5 ;;
    LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{e1}} {{cr.tmp}} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB.FIRST ; DEC LR4 1 ; LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    SET LR7 CR0 ;; INC LR7 2 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ; DEC LR4 2 ;;
    LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; DEC LR1 2 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{cr.refine}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    SET LR7 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 4 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    SET LR7 CR1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{e1}} ; ACC.ADD ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
{% endif %}
{% set fn = 'identity' if act_out0 == 'silu' or (act_out0 == 'hardswish' and m > 1) else 'generic' %}
{% if chunks > 1 %}
    DEC LR13 1 ; BEQ LR13 CR1 tail ;;
{% else %}
    BEQ LR12 CR1 tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{fn}} {{cr.body}}.L {{oq}} {{cr.out0}} LR3 ; B stored ;;
tail:
    ACTIVATE.QUANTIZE {{fn}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;;
{% if chunks > 1 %}
    {{number('LR13', chunks)}}
{% endif %}
stored:
    INC LR3 1 ; INC LR9 1 ; DEC LR12 1 ; BNE LR12 CR1 group ;;
    INC LR5 1 ;;
    {{number('LR1', n)}}
    BLT.S LR5 LR1 channel ;;
{% if in0_d0 > 1 %}
    {{number('LR1', k * pitch)}}
    ADD LR2 LR2 LR1 ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
{% endif %}
    HALT ;;
