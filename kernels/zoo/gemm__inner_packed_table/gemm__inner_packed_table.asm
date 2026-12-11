{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = (cr.tail if out0_d3 <= 128 else cr.full) ~ '.L' %}
{% set paired = false %}
{% set packed = in0_d3 <= 128 and in0_d3 % 64 == 0 %}
{% set group_rows = 4 * ((9 * in0_d3 + 511) // 512) %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set samples = 16 if out0_d3 >= 128 and k >= 32 else 32 %}
{% set parts = 2 if act_out0 == 'silu' and out0_d3 >= 64 else 3 %}
{% macro mac(op, extra='') %}
    MULT.RC.VE {{ 'LR11' if packed else 'LR0' }} LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(29, -1, -1) if value >= 2 ** bit %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if value // (2 ** bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR1 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endif %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% if paired %}
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR1 CR0 ;;
    INC LR10 128 ; INC LR14 129 ;;
    INC LR10 128 ; INC LR14 255 ;;
{% endif %}
channel:
    SET LR12 LR6 ; SET LR15 CR0 ;;
{% if paired %}
    SET LR7 LR8 ; SET LR11 LR8 ; SET LR15 LR8 ;;
    INC LR7 64 ; INC LR11 128 ; INC LR15 192 ;;
{% endif %}
batch:
    SET LR2 CR0 ;;
    {% if not packed and chunks > 1 %}{{ number('LR11', chunks) }}{% endif %}
tile:
{% if paired %}
    {# Each weight row holds the same component for two adjacent taps. #}
    INC LR1 128 ; LD.MULT R0 LR5 {{ cr.b }} ; SET LR4 LR2 ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    ADD LR4 LR4 {{ cr.pitch }} ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR1 ;;
    LD.MULT R1 LR6 {{ cr.w }} ;;
{% for p in range(k // 2) %}
    {% set a, b = ('LR0', 'LR1') if p % 2 == 0 else ('LR10', 'LR14') %}
    {% set c, d = ('LR10', 'LR14') if p % 2 == 0 else ('LR0', 'LR1') %}
    MULT.RC.VE {{ a }} LR11 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ c }}{% endif %} ;;
    MULT.RC.VE {{ b }} LR15 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE {{ a }} LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ d }}{% endif %} ;;
    MULT.RC.VE {{ b }} LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }}{% else %}; INC LR2 1 ; SET LR1 CR0 ; SET LR4 CR0 {% endif %} ;;
{% endfor %}
{% else %}
    {# Consume each bias component while loading the next; load the first input on the last component. #}
{% if packed %}
    SET LR4 LR15 ; SET LR1 LR2 ; SET LR7 CR0 ;;
    INC LR1 1 ; INC LR7 10 ;;
packed_group:
    BLT.S LR1 LR7 packed_slot ;;
    DEC LR1 9 ; INC LR4 {{ group_rows }} ; B packed_group ;;
packed_slot:
    SET LR11 CR0 ;;
    {% for i in range(8) %}
    BEQ LR1 CR1 packed_ready ;;
    DEC LR1 1 {% if ((i+1)*in0_d3)//128 != (i*in0_d3)//128 %}; INC LR4 1{% endif %} ;;
    {% if ((i+1)*in0_d3)//128 != (i*in0_d3)//128 %}
    SET LR11 CR0 ;;
    {% if ((i+1)*in0_d3)%128 %}INC LR11 {{ ((i+1)*in0_d3)%128 }} ;;{% endif %}
    {% else %}
    INC LR11 {{ in0_d3 }} ;;
    {% endif %}
    {% endfor %}
packed_ready:
{% else %}
    ADD LR4 LR2 LR15 ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.b }} ; SET LR7 {{ cr.k }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ; DEC LR7 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% macro ld_weight() -%}
    LD.MULT R0 LR6 {{ cr.w }}
{%- endmacro %}
    {{ ld_weight() }} ; INC LR6 1 ;;
{% if k > 1 %}
tap:
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1 ; ADD LR4 LR4 ' ~ cr.plane_stride) }}
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
    {{ mac('ACC.ADD', '; DEC LR7 1 ; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S CR0 LR7 tap ;;
{% endif %}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
    {{ mac('ACC.ADD') }}
    INC LR2 1 ;;
{% endif %}
{% if act_out0 == 'hardswish' %}
    SET LR1 LR10 ;; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR4 CR0 ; SET LR1 CR0 ;; INC LR4 5 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    SET LR7 LR10 ;; DEC LR7 2 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {# Keep the activation sum in order while issuing the next scratch read in the same word. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_samples ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    SET LR1 LR10 ;; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ; SET LR4 CR0 ;; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR4 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% elif act_out0 == 'silu' %}
    {% set fine = out0_d3 <= 16 %}
    {% set sq = oq if out0_d3 > 8 else iq %}
    {# Clamp the negative tail inside the LUT; the positive tail passes through.
       Average symmetric sub-bin samples to recover precision near zero. #}
    {% if not paired %}SET LR1 CR0 ; SET LR4 CR0 ;;{% endif %}
{% if fine %}
    SET LR7 LR10 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
{% endif %}
    INC LR4 9 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 {{ 5 if fine else 1 }} ; LD.MULT R0 LR4 {{ cr.neg }} {% if not fine %}; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% endif %} ;;
{% if fine %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; DEC LR7 2 ;;
silu_sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_sample ;;
{% else %}
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endfor %}
{% endif %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% if fine %}
    {% if out0_d3 > 8 %}
    SET LR4 LR10 ;; INC LR4 8 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;; SET LR4 CR0 ;; INC LR4 12 ;;
    {% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
silu_sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 silu_sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ;;
    {# Near zero, blend in x*(1/2+x/4) to avoid the coarse first LUT interval. #}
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
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% elif paired %}; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; SET LR1 CR0 {% endif %};;
{% endfor %}
{% endif %}
{% else %}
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
{% if out0_d3 > 128 and out0_d3 % 128 %}
    BEQ LR11 CR1 tail_chunk ;;
    {{ store(fn, ds) }}
    DEC LR11 1 ; B advance ;;
tail_chunk:
    {{ store(fn, cr.tail ~ '.L') }}
    {{ number('LR11', chunks) }}
advance:
{% elif not paired %}
    {{ store(fn, ds) }}
{% endif %}
{% if paired %}
    INC LR3 1 ; SET LR6 LR12 ; DEC LR5 2 ; BLT.S LR2 {{ cr.pitch }} tile ;;
{% else %}
    INC LR3 1 ; BEQ LR2 LR13 batch_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B tile ;;
{% endif %}
{% if in0_d0 > 1 %}
batch_end:
    ADD LR15 LR15 LR14 ;;
    {{ number('LR1', in0_d0 * in0_d1 * (group_rows * ((in0_d2 + 8)//9) if packed else in0_d2 * chunks)) }}
    BEQ LR15 LR1 channel_end ;;
    {{ number('LR1', (n - 1) * in0_d2 * chunks) }}
    ADD LR3 LR3 LR1 ; SET LR6 LR12 ; DEC LR5 2 ; B batch ;;
channel_end:
    {{ number('LR1', (in0_d0 - 1) * n * in0_d2 * chunks) }}
    SUB LR3 LR3 LR1 ;;
{% endif %}
{% if in0_d0 == 1 %}batch_end:{% endif %}
    INC LR9 1 ; INC.MODP2 LR8 CR1 7 ;;
    BEQ LR9 {{ cr.n }} done ;;
    BNE LR8 CR0 same_weights ;;
    INC LR5 1 ; B channel ;;
same_weights:
    {% if paired %}B channel{% else %}DEC LR5 2 ; SET LR6 LR12 ; B channel{% endif %} ;;
done:
    HALT ;;
