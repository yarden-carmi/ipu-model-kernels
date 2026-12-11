{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set pack = [1, 128 // out0_d3] | max %}
{% set partial = out0_d2 % pack != 0 or out0_d3 % 128 != 0 and out0_d3 > 128 %}
{% set full_rows = (out0_d2 + pack - 1) // pack * ((out0_d3 + 127) // 128) - (1 if partial else 0) %}
{% macro mac(ds, extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {{ extra }} ;;
{% endmacro %}
{% macro swish_samples(ds, sq, count, control, tag) %}
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    INC LR4 {{ control }} ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR7 {{ count - 1 }} ;;
    ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
swish_sample_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 swish_sample_{{ tag }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    DEC LR7 1 ;;
swish_sum_{{ tag }}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 swish_sum_{{ tag }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR9 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
{% macro row(ds, tag) %}
    SET LR6 LR12 ; SET LR7 LR2 ; SET LR15 {{ cr.k }} ;;
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(3) %}
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 2 %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }}{% endif %} ;;
{% endfor %}
    DEC LR5 2 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} ; DEC LR15 1 ;;
{% if k > 1 %}
tap_{{ tag }}:
    {{ mac(ds, '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w ~ ' ; ADD LR7 LR7 ' ~ cr.plane) }}
    {{ mac(ds, '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w) }}
    {{ mac(ds, '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w ~ ' ; DEC LR15 1') }}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; BLT.S CR0 LR15 tap_{{ tag }} ;;
{% endif %}
    {{ mac(ds, '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w) }}
    {{ mac(ds, '; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w) }}
    {{ mac(ds, '; INC LR6 1') }}
{% if act_out0 == 'silu' %}
{% if out0_d3 <= 16 %}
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
{% if out0_d3 <= 8 %}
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
{% endif %}
{% else %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR4 9 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% set samples = 16 if out0_d3 >= 64 else 32 %}
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
{% endfor %}
{% endif %}
{% elif act_out0 == 'hardswish' %}
    {# Clamp the negative identity tail, then average centered sub-bin samples.
       Wider output exponents need wider scratch exponents, too. #}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR15 CR0 ;;
    INC LR15 255 ;;
    INC LR15 73 ;; {# qf(1, 4, 8, 0) #}
    BEQ LR15 {{ oq }} swish_wide_{{ tag }} ;;
    DEC LR15 32 ;; {# qf(1, 2, 8, 0) #}
    BEQ LR15 {{ oq }} swish_medium_{{ tag }} ;;
    {{ swish_samples(ds, cr.full ~ '.H', 128, 10, tag ~ '_std') }}
    B swish_end_{{ tag }} ;;
swish_medium_{{ tag }}:
    {{ swish_samples(ds, cr.full ~ '.H', 32, 23, tag ~ '_medium') }}
    B swish_end_{{ tag }} ;;
swish_wide_{{ tag }}:
    {{ swish_samples(ds, oq, 32, 23, tag ~ '_wide') }}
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
    SET LR2 LR14 ;;
{% if out0_d3 > 128 and out0_d3 % 128 != 0 %}
    SET LR11 {{ cr.plane }} ;;
spatial_line:
    SET LR10 CR0 ;;
    {% for i in range((out0_d3 // 128 + 254) // 255) %}
    INC LR10 {{ [255, out0_d3 // 128 - 255 * i] | min }} ;;
    {% endfor %}
full_chunk:
    {{ row(cr.tail ~ '.L', 'chunk') }}
    DEC LR10 1 ; DEC LR11 1 ;;
    BLT.S CR0 LR10 full_chunk ;;
    {{ row(cr.tail ~ '.H', 'tail') }}
    DEC LR11 1 ;;
    BLT.S CR0 LR11 spatial_line ;;
{% elif full_rows > 0 %}
    SET LR11 {{ cr.plane }} ;;
    {% if partial %}DEC LR11 1 ;;{% endif %}
pixel:
    {{ row(cr.tail ~ '.L', 'full') }}
    DEC LR11 1 ;;
    BLT.S CR0 LR11 pixel ;;
{% endif %}
{% if partial and out0_d3 <= 128 %}
    {{ row(cr.tail ~ '.H', 'tail') }}
{% endif %}
    INC LR9 1 ; INC.MODP2 LR8 CR1 7 ;;
    BEQ LR9 LR13 batch_end ;;
    BNE LR8 CR0 channel ;;
    SET LR12 LR6 ; INC LR5 3 ; B channel ;;
batch_end:
{% if in0_d0 > 1 %}
    BEQ LR3 {{ cr.out_rows }} done ;;
    ADD LR14 LR2 CR0 ;;
    SET LR15 {{ cr.k }} ; DEC LR15 1 ;;
    BEQ LR15 CR0 batch ;;
next_batch_offset:
    ADD LR14 LR14 {{ cr.plane }} ; DEC LR15 1 ; BLT.S CR0 LR15 next_batch_offset ;;
    B batch ;;
done:
{% endif %}
    HALT ;;
