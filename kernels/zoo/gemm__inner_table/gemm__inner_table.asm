{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.tail ~ '.L' %}
{% macro mac(op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro swish_average(sq, control, tag, count=4096) %}
    {# Average evenly spaced LUT samples to recover sub-bin precision. #}
    SET LR4 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    {% for i in range((count - 1) // 255) %}
    INC LR7 255 ;;
    {% endfor %}
    INC LR4 {{ control }} ; INC LR7 {{ (count - 1) % 255 }} ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; DEC LR7 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
sample_{{ tag }}:
    {# The store sees the incremented address; BLT.S compares the old index. #}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample_{{ tag }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_{{ tag }}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_{{ tag }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
batch:
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR8 CR0 ;;
    SET LR2 CR0 ;;
channel:
    SET LR15 CR0 ;;
spatial:
    {# One accumulator lane per horizontal pixel, with no input staging. #}
    SET LR6 LR12 ; ADD LR11 LR9 LR15 ;;
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(3) %}
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT R0 LR5 {{ cr.b }} ; INC LR5 1{% else %}LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; DEC LR5 2{% endif %} ;;
{% endfor %}
    ADD LR7 LR12 {{ cr.weight_end }} ;;
    LD.MULT R0 LR6 {{ cr.w }} ;;
tap:
    {{ mac(extra='; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w ~ ' ; ADD LR11 LR11 ' ~ cr.pitch) }}
    {{ mac(extra='; INC LR6 1 ; LD.MULT R0 LR6 ' ~ cr.w) }}
    {{ mac(extra='; INC LR6 1') }}
    BEQ LR6 LR7 final_tap ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} ; B tap ;;
final_tap:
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
{% elif act_out0 == 'hardswish' %}
    SET LR4 CR0 ;;
    INC LR4 255 ;;
    INC LR4 73 ;;
    BEQ LR4 {{ oq }} swish_wide ;;
    INC LR4 32 ;;
    BEQ LR4 {{ oq }} swish_e6 ;;
    {# hardswish(x) = relu(x) + hardswish(-abs(x)). Accumulate the
       bounded correction separately so its small values retain precision. #}
    SET LR4 CR0 ; SET LR1 CR0 ;;
    INC LR4 13 ;;
    {% for i in range(16) %}INC LR1 255 ;;{% endfor %}
    INC LR1 16 ;;
    ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    INC LR4 7 ;;
    SET LR1 CR0 ;;
    INC LR1 255 ;;
    INC LR1 41 ;;
    BEQ LR1 {{ iq }} correction_offset ;;
    INC LR4 1 ;;
correction_offset:
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    {{ swish_average(cr.full ~ '.H', 10, 'correction') }}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    B swish_flush ;;
swish_wide:
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    {{ swish_average(cr.full ~ '.L', 10, 'wide') }}
swish_flush:
    INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; B swish_done ;;
swish_e6:
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    {{ swish_average(cr.full ~ '.H', 15, 'coarse', 128) }}
    B swish_done ;;
swish_done:
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR4 CR0 ;; INC LR4 3 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
{% set fn = 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' %}
{% if in0_d3 > 128 and in0_d3 % 128 %}
    SET LR4 CR0 ;;
{% for i in range((in0_d3 + 127)//128 // 255 + 1) if (in0_d3+127)//128 > i*255 %}
    INC LR4 {{ [255, (in0_d3+127)//128 - i*255]|min }} ;;
{% endfor %}
    DEC LR4 1 ;;
    SET LR1 LR15 ;;
{% if (in0_d3 + 127) // 128 > 1 %}
tail_index:
    BLE.S LR1 LR4 tail_index_done ;;
{% for i in range(((in0_d3 + 127) // 128 + 254) // 255) %}
    DEC LR1 {{ [255, (in0_d3 + 127) // 128 - i * 255] | min }} ;;
{% endfor %}
    B tail_index ;;
tail_index_done:
{% endif %}
    BEQ LR1 LR4 tail_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
{% if in0_d3 > 128 and in0_d3 % 128 %}
    B stored ;;
tail_store:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.H {{ oq }} {{ cr.out0 }} LR3 ;;
stored:
{% endif %}
    INC LR3 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.pitch }} spatial ;;
    INC LR2 1 ;;
    BEQ LR2 LR13 next_batch ;;
    INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 channel ;;
    INC LR5 3 ; SET LR12 LR6 ; B channel ;;
next_batch:
    ADD LR9 LR9 {{ cr.batch_skip }} ;;
    BLT.S LR9 LR14 batch ;;
    HALT ;;
