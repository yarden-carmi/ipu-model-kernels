{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set pack = [out0_d3, [1, [4, 128 // out0_d2] | min] | max] | min %}
{% set partial = out0_d3 % pack != 0 or out0_d2 % 128 != 0 and out0_d2 > 128 %}
{% set full_rows = (out0_d3 + pack - 1) // pack * ((out0_d2 + 127) // 128) - (1 if partial else 0) %}
{% set ip = [1, 128 // in0_d1] | max %}
{% set groups = (in0_d3 + ip - 1) // ip %}
{% set spatial_batches = in0_d1 * ((in0_d3 + pack - 1) // pack) * ((in0_d2 + 127) // 128) %}
{% set scalar = false %}
{% set dual = false %}
{% set plane = cr.spatial_steps ~ '.L' %}
{% set bank = cr.spatial_steps ~ '.H' %}
{% set gather_fast = dual and ip <= 8 and k <= 128 and not partial and out0_d3 <= 128 and 4 <= pack * groups <= 32 %}
{% macro imm(r, v) %}
    SET {{ r }} CR0 ;;
    {% if v > 0 %}
    {% for i in range(v.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;
    {% if (v // (2**i)) % 2 %}INC {{ r }} 1 ;;{% endif %}
    {% else %}INC {{ r }} 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}
{% macro listword(r, start, count, stride) %}
    {% set x = namespace(v=0) %}
    {% for j in range(4) %}
        {% set idx = start+j-(8-count) %}
        {% if idx >= 0 %}{% set x.v = x.v + idx * stride * 256**j %}{% endif %}
    {% endfor %}
    {{ imm(r,x.v) }}
{% endmacro %}
{% macro mac(ds, extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {{ extra }} ;;
{% endmacro %}
{% macro swish_samples(ds, sq, count, control, tag) %}
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    {% if control == 26 %}
    INC LR4 29 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 29 ;;
    {% endif %}
    INC LR4 {{ control }} ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    {{ imm('LR7', (count // 2 if control == 26 else count) - 2) }}
    ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
swish_sample_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 swish_sample_{{ tag }} ;;
    {% if control == 26 %}
    INC LR4 3 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; DEC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    {{ imm('LR7', count - 2) }}
swish_second_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 swish_second_{{ tag }} ;;
    {% endif %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
swish_sum_{{ tag }}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 swish_sum_{{ tag }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR9 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR8 CR0 ;;
batch:
{% if false %}
    {% if gather_fast %}
    {# Unroll the fixed row offsets. The load in each reshape word primes
       the next selected input row, skipping rows belonging to the other bank. #}
    SET LR8 CR0 ; SET LR15 {{ cr.tap_count }} ;;
    {{ listword('LR6',0,ip,in0_d1) }}
    {{ listword('LR7',4,ip,in0_d1) }}
    {% set rem = in0_d3 % ip %}
    {% if rem %}SET LR12 LR6 ; SET LR13 LR7 ;; ADDBI LRD12 {{ -(ip-rem)*in0_d1 }} ;;{% endif %}
    {% for b in range(2) %}
    {% set entries = namespace(items=[]) %}
    {% for g in range(pack * groups) if (g // 2) % 2 == b %}
        {% set entries.items = entries.items + [g] %}
    {% endfor %}
    {% if entries.items %}
    gather_channel_{{ b }}:
    SET LR10 LR14 ; SET LR9 {{ plane }} ;;
    {{ listword('LR4',0,ip,1) }}
    {{ listword('LR5',4,ip,1) }}
    {% if entries.items[0] %}INC LR10 {{ entries.items[0] }} ;;{% endif %}
    gather_tile_{{ b }}:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    {% set pos = namespace(dst=0) %}
    {% for g in entries.items %}
        {% set col = g % groups * ip %}
        {% set num = [ip,in0_d3-col] | min %}
        {% set dst = g // groups * in0_d3 + col %}
        {% set shift = dst - pos.dst - (ip-num) %}
        MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ iq }} ; ACC.RESHAPE {{ 'LRD6' if num == ip else 'LRD12' }} LRD4 {{ 8-num }}
        {% if shift %}; ADDBI LRD4 {{ shift }}{% endif %}
        {% if not loop.last %}; INC LR10 {{ entries.items[loop.index] - g }} ; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
        {% set pos.dst = dst - (ip-num) %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ iq }} {{ cr.spatial }} LR8 ;;
    ADDBI LRD4 {{ -pos.dst }} ;;
    INC LR8 1 ; INC LR10 {{ pack*groups + entries.items[0] - entries.items[-1] }} ; DEC LR9 1 ; BLT.S CR1 LR9 gather_tile_{{ b }} ;;
    ADDBI LRD6 1 ; {% if rem %}ADDBI LRD12 1 ;{% endif %} DEC LR15 1 ; BLT.S CR1 LR15 gather_channel_{{ b }} ;;
    {% if not loop.last %}ADDBI LRD6 {{ -k }} ; {% if rem %}ADDBI LRD12 {{ -k }} ;{% endif %} SET LR15 {{ cr.tap_count }} ;;{% endif %}
    {% endif %}
    {% endfor %}
    {{ imm('LR13',n) }}
    {% else %}
    SET LR8 CR0 ; SET LR15 {{ cr.tap_count }} ;;
    {# Gather packed pixels into spatial tiles for the channel MAC loop.
       Where the input's row scales need separation, place alternate pairs
       of source rows in disjoint lanes of two separately quantized banks. #}
    {{ listword('LR6',0,ip,in0_d1) }}
    {{ listword('LR7',4,ip,in0_d1) }}
    {{ listword('LR4',0,ip,1) }}
    {{ listword('LR5',4,ip,1) }}
    {% if dual %}
    SET LR11 CR1 ;;
    INC LR11 2 ;;
    SET LR13 CR1 ;;
    INC LR13 1 ;;
transpose_bank:
    SET LR15 {{ cr.tap_count }} ;;
    {% else %}SET LR11 LR13 ;;{% endif %}
transpose_channel:
    SET LR10 LR14 ; SET LR9 {{ plane }} ;;
    {% if dual %}SET LR1 LR11 ;;{% endif %}
    DEC LR10 1 ;;
transpose_tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR2 CR0 ;;
    INC LR2 {{ pack }} ;;
    {% if partial %}
    BNE LR9 CR1 transpose_line ;;
    SET LR2 CR0 ;;
    INC LR2 {{ (in0_d2-1)%pack+1 }} ;;
    {% endif %}
transpose_line:
    {% set counter = 'LR12' if dual else 'LR1' %}
    SET {{ counter }} CR0 ;;
    INC {{ counter }} {{ groups if in0_d3 % ip == 0 else groups-1 }} ;;
    {% if groups > 1 or in0_d3 % ip == 0 %}
transpose_group:
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ; DEC {{ counter }} 1 {% if dual %}; INC.MODP2 LR1 CR1 2{% endif %} ;;
    {% if dual %}BGE.S LR1 LR13 skip_group ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ iq }} ; ACC.RESHAPE LRD6 LRD4 {{ 8-ip }} ;;
    {% if dual %}skip_group:{% endif %}
    ADDBI LRD4 {{ ip }} ; BLT.S CR0 {{ counter }} transpose_group ;;
    {% endif %}
    {% if in0_d3 % ip %}
    {% set rem = in0_d3 % ip %}
    {% if dual %}
    INC.MODP2 LR1 CR1 2 ;;
    BGE.S LR1 LR13 skip_tail ;;
    {% endif %}
    SET LR12 LR6 ; SET LR13 LR7 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ; ADDBI LRD12 {{ -(ip-rem)*in0_d1 }} ; ADDBI LRD4 {{ -(ip-rem) }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ iq }} ; ACC.RESHAPE LRD12 LRD4 {{ 8-rem }} ;;
    {% if dual %}
    SET LR13 CR1 ; ADDBI LRD4 {{ ip }} ;;
    INC LR13 1 ; B tail_done ;;
skip_tail:
    INC LR10 1 ; ADDBI LRD4 {{ rem }} ;;
tail_done:
    {% else %}ADDBI LRD4 {{ ip }} ;;{% endif %}
    {% endif %}
    DEC LR2 1 ; BLT.S CR1 LR2 transpose_line ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ iq }} {{ cr.spatial }} LR8 ;;
    {% if partial %}
    BEQ LR9 CR1 transpose_reset_tail ;;
    {% endif %}
    INC LR8 1 ; DEC LR9 1 ; ADDBI LRD4 {{ -pack * out0_d3 }} ; BLT.S CR1 LR9 transpose_tile ;;
    {% if partial %}
transpose_reset_tail:
    INC LR8 1 ; ADDBI LRD4 {{ -((in0_d2-1)%pack+1) * out0_d3 }} ;;
    {% endif %}
    ADDBI LRD6 1 ; DEC LR15 1 ; BLT.S CR1 LR15 transpose_channel ;;
    {% if dual %}
    BNE LR8 {{ bank }} transpose_done ;;
    SET LR11 CR1 ; ADDBI LRD6 {{ -k if k < 128 else -128 }} ; B transpose_bank ;;
transpose_done:
    {{ imm('LR13',n) }}
    {% else %}SET LR13 LR11 ;;{% endif %}
    {% endif %}
{% endif %}
    SET LR12 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
{% macro row(ds, tag) %}
    {% if dual %}
    ADD LR4 LR2 {{ bank }} ; SET LR1 CR0 ;;
    INC LR1 128 ; SUB LR4 LR4 {{ plane }} ;;
    {% endif %}
    SET LR6 LR12 ; ADD LR7 LR14 LR2 ; SET LR15 {{ cr.tap_count }} ;;
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(3) %}
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 2 %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }}{% endif %} ;;
{% endfor %}
    DEC LR5 2 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} {% if not scalar %}; DEC LR15 1{% endif %} ;;
{% if scalar %}
    {# A single pixel already has its reduction axis on the input lanes. #}
dot_{{ tag }}:
    {% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ iq }} ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    {% endfor %}
    DEC LR15 1 ; BEQ LR15 CR1 dot_end_{{ tag }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; B dot_{{ tag }} ;;
dot_end_{{ tag }}:
{% else %}
{% if k > 1 %}
tap_{{ tag }}:
    {% for digit in range(3) %}
    {% set loadw = '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w %}
    {% set nexta = '; ADD LR7 LR7 ' ~ plane ~ ' ; LD.MULT.CYCLIC LR7 ' ~ cr.in0 ~ ' LR0' %}
    {% set nextb = '; ADD LR4 LR4 ' ~ plane ~ ' ; LD.MULT.CYCLIC LR4 ' ~ cr.spatial ~ ' LR1' %}
    {{ mac(ds, (nexta if digit == 2 else nextb if digit == 0 else '') if dual else loadw) }}
    {% if dual %}MULT.RC.VE LR1 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {{ loadw }} {% if digit == 2 %}; DEC LR15 1 ; BLT.S CR1 LR15 tap_{{ tag }}{% endif %} ;;{% endif %}
    {% endfor %}
    {% if not dual %}ADD LR7 LR7 {{ plane }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR15 1 ; BLT.S CR1 LR15 tap_{{ tag }} ;;{% endif %}
{% endif %}
    {% for digit in range(3) %}
    {% set loadw = '; INC LR6 1' ~ (' ; LD.MULT R0 LR6 ' ~ cr.w if digit < 2 else '') %}
    {% set nextb = '; ADD LR4 LR4 ' ~ plane ~ ' ; LD.MULT.CYCLIC LR4 ' ~ cr.spatial ~ ' LR1' %}
    {{ mac(ds, (nextb if digit == 0 else '') if dual else loadw) }}
    {% if dual %}MULT.RC.VE LR1 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {{ loadw }} ;;{% endif %}
    {% endfor %}
{% endif %}
{% if act_out0 == 'silu' %}
{% if out0_d3 > 8 %}
    {% set sq = cr.full ~ '.H' %}
    SET LR4 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    {% for i in range(8) %}INC LR7 255 ;;{% endfor %}
    INC LR7 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
silu_samples_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_samples_{{ tag }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
silu_reduce_{{ tag }}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 silu_reduce_{{ tag }} ;;
    {# Remove the leading interpolation error near the zero crossing. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; INC LR4 1 ; SET LR1 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.MAX ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR7 CR0 ;; INC LR7 128 ;;
    MULT.VE LR7 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR7 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ;;
{% else %}
{% if true %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR10 255 ;;
    INC LR10 255 ;;
    INC LR10 2 ;;
    SET LR7 LR10 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
    INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 5 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ; DEC LR7 2 ;;
silu_sample_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_sample_{{ tag }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
silu_sum_{{ tag }}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 silu_sum_{{ tag }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    INC LR7 2 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    INC LR4 7 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ; DEC LR4 4 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 5 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; DEC LR7 2 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; INC LR7 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; DEC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    DEC LR4 4 ;;
    INC LR7 1 ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    DEC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; SET LR4 CR0 ;;
    INC LR4 13 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR4 9 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% set samples = 16 %}
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
{% endfor %}
{% endif %}
{% endif %}
{% elif act_out0 == 'hardswish' %}
    {# Clamp the negative identity tail, then average centered sub-bin samples.
       Scratch preserves independently quantized samples for the reduction.
       Wider output exponents need wider scratch exponents, too. #}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR15 CR0 ;;
    INC LR15 255 ;;
    INC LR15 73 ;; {# qf(1, 4, 8, 0) #}
    BEQ LR15 {{ oq }} swish_wide_{{ tag }} ;;
    DEC LR15 32 ;; {# qf(1, 2, 8, 0) #}
    BEQ LR15 {{ oq }} swish_medium_{{ tag }} ;;
    {{ swish_samples(ds, cr.full ~ '.H', 2048, 26, tag ~ '_std') }}
    B swish_end_{{ tag }} ;;
swish_medium_{{ tag }}:
    {{ swish_samples(ds, cr.full ~ '.H', 32, 23, tag ~ '_medium') }}
    B swish_end_{{ tag }} ;;
swish_wide_{{ tag }}:
    {{ swish_samples(ds, oq, 256, 31, tag ~ '_wide') }}
swish_end_{{ tag }}:
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
{% set fn = 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
    {{ store(fn, ds) }}
    INC LR3 1 ; INC LR2 1 ;;
{% endmacro %}
channel:
    SET LR2 CR0 ;;
{% if out0_d2 > 128 and out0_d2 % 128 != 0 %}
    SET LR11 {{ plane }} ;;
spatial_line:
    SET LR10 CR0 ;;
    {% for i in range((out0_d2 // 128 + 254) // 255) %}
    INC LR10 {{ [255, out0_d2 // 128 - 255 * i] | min }} ;;
    {% endfor %}
full_chunk:
    {{ row(cr.tail ~ '.L', 'chunk') }}
    DEC LR10 1 ; DEC LR11 1 ;;
    BLT.S CR0 LR10 full_chunk ;;
    {{ row(cr.tail ~ '.H', 'tail') }}
    DEC LR11 1 ;;
    BLT.S CR0 LR11 spatial_line ;;
{% elif full_rows > 0 %}
    SET LR11 {{ plane }} ;;
    {% if partial %}DEC LR11 1 ;;{% endif %}
pixel:
    {{ row(cr.tail ~ '.L', 'full') }}
    DEC LR11 1 ;;
    BLT.S CR0 LR11 pixel ;;
{% endif %}
{% if partial and out0_d2 <= 128 %}
    {{ row(cr.tail ~ '.H', 'tail') }}
{% endif %}
    INC LR9 1 ; INC.MODP2 LR8 CR1 7 {% if scalar %}; SET LR12 LR6{% endif %} ;;
    BEQ LR9 LR13 batch_end ;;
    BNE LR8 CR0 channel ;;
    SET LR12 LR6 ; INC LR5 3 ; B channel ;;
batch_end:
{% if in0_d0 > 1 %}
    {{ imm('LR15', in0_d0 * spatial_batches) }}
    {{ imm('LR10', spatial_batches) }}
    ADD LR14 LR14 LR10 ;;
    BLT.S LR14 LR15 batch ;;
{% endif %}
    HALT ;;
