{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set row_ds = (cr.tail if out0_d3 <= 128 else cr.full) ~ '.L' %}
{# Keep all four spatial rows live through the dot product and activation. #}
{% set spatial4 = act_out0 == 'hardswish' and in0_d0 == 1 and 4 <= in0_d2 <= 1020 and in0_d2 % 4 == 0 and in0_d2 == out0_d2 and in0_d3 == out0_d3 and 4 * in0_d3 <= 128 %}
{# On narrow rows, activate before realigning to avoid rounding the preactivation. #}
{% set shift_after = act_out0 == 'hardswish' and in0_d0 == 1 and in0_d2 > 1 and in0_d3 <= 8 and not spatial4 %}
{% set ds = cr.full ~ '.L' if spatial4 or shift_after else row_ds %}
{% set paired = act_out0 == 'silu' and in0_d0 == 1 and out0_d3 in [64, 128] and k % 2 == 0 and k <= 64 %}
{% set samples = 16 if paired and n <= 64 else 32 %}
{# Paired weights wrap every 64 output channels; the bias rows still hold 128. #}
{% set bias_idx = 'LR8' if n <= 64 else 'LR13' %}
{% set parts = 2 if act_out0 == 'silu' and out0_d3 >= 64 else 3 %}
{% set packed_spatial = not spatial4 and in0_d3 < 128 and in0_d2 > 1 %}
{% set input_pitch = ((in0_d2 + 3) // 4) * ((4 * in0_d3 + 127) // 128) %}
{% macro mac(op, extra='') %}
    MULT.RC.VE {{ 'LR1' if packed_spatial else 'LR0' }} LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% if not packed_spatial and not spatial4 %}
    SET LR13 CR0 ;;
    {% for i in range(((out0_d3 + 127) // 128) // 255) %}INC LR13 255 ;;{% endfor %}
    {% if ((out0_d3 + 127) // 128) % 255 %}INC LR13 {{ ((out0_d3 + 127) // 128) % 255 }} ;;{% endif %}
{% endif %}
{% if spatial4 %}
    SET LR11 CR0 ;; INC LR11 {{ in0_d2 // 4 }} ;;
{% endif %}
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
    DEC LR3 1 ;;
    {% if n > 64 %}SET LR13 CR0 ;;{% endif %}
{% endif %}
channel:
    SET LR12 LR6 ; SET LR15 CR0 ;;
{% if paired %}
    SET LR7 LR8 ; SET LR11 LR8 ; SET LR15 LR8 ;;
    INC LR7 64 ; INC LR11 128 ; INC LR15 192 ;;
{% endif %}
batch:
    SET LR2 CR0 {% if not paired and not spatial4 %}; SET LR11 LR13 {% endif %} ;;
{% if paired %}    LD.MULT R0 LR5 {{ cr.b }} ;;
{% endif %}
tile:
{% if paired %}
    {# Bias is preloaded at batch entry or by the preceding tile's store.
       Each weight row holds the same component for two adjacent taps. #}
    MULT.EE {{ bias_idx }} CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ; SET LR4 LR2 ; SET LR1 CR0 ;;
    MULT.EE {{ bias_idx }} CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR1 128 ;;
    ADD LR4 LR4 {{ cr.pitch }} ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR1 ;;
    LD.MULT R1 LR6 {{ cr.w }} ;;
{% for p in range(k // 2) %}
    {% set a, b = ('LR0', 'LR1') if p % 2 == 0 else ('LR10', 'LR14') %}
    {% set c, d = ('LR10', 'LR14') if p % 2 == 0 else ('LR0', 'LR1') %}
    MULT.RC.VE {{ a }} LR11 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ c }}{% endif %} ;;
    MULT.RC.VE {{ b }} LR15 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE {{ a }} LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ d }}{% else %}; SET LR4 CR0{% endif %} ;;
    MULT.RC.VE {{ b }} LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }}{% else %}; INC LR2 1 ; SET LR1 CR0 ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }}{% endif %} ;;
{% endfor %}
{% else %}
    {# Consume each bias component while loading the next; load the first input on the last component. #}
{% if packed_spatial %}
    SET LR4 CR0 ; SET LR7 LR2 ; SET LR1 CR0 ;;
    INC LR1 4 ;;
packed_div:
    BLT.S LR7 LR1 packed_remainder ;;
    INC LR4 {{ (4 * in0_d3 + 127) // 128 }} ; INC LR1 4 ; B packed_div ;;
packed_remainder:
    DEC LR1 4 ;; SUB LR7 LR7 LR1 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    LD.MASK LR7 {{ cr.masks }} ;;
    BEQ LR7 CR0 packed_ready ;;
{% for slot in range(1, 4) %}
    {% set pos = slot * in0_d3 % 128 %}
    {% set base = pos - ([0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 0, 0][pos % 16]) %}
    DEC LR7 1 ;; BNE LR7 CR0 packed_slot_{{ slot }}_next ;;
    INC LR1 {{ base }} ; INC LR14 {{ pos - base }} ; B packed_ready ;;
packed_slot_{{ slot }}_next:
    NOP ;;
{% endfor %}
packed_ready:
    ADD LR4 LR4 LR15 ; LD.MULT R0 LR5 {{ cr.b }} ; SET LR7 CR0 ;;
{% else %}
    LD.MULT R0 LR5 {{ cr.b }} ; ADD LR4 LR2 LR15 ; SET LR7 CR0 ;;
{% endif %}
{% for i in range(k // 255) %}    INC LR7 255 ;;{% endfor %}
{% if k % 255 %}    INC LR7 {{ k % 255 }} ;;{% endif %}
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ; DEC LR7 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% macro ld_weight() -%}
    LD.MULT R0 LR6 {{ cr.w }}
{%- endmacro %}
    {{ ld_weight() }} ; INC LR6 1 ;;
{% if k > 1 %}
tap:
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1' ~ (' ; ADD LR4 LR4 LR11' if spatial4 else (' ; INC LR4 ' ~ input_pitch if packed_spatial else ' ; ADD LR4 LR4 ' ~ cr.pitch))) }}
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
    {{ mac('ACC.ADD', '; DEC LR7 1 ; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S CR0 LR7 tap ;;
{% endif %}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
    {{ mac('ACC.ADD') }}
    INC LR2 1 ;;
{% endif %}
{% if packed_spatial %}
    SET LR7 CR0 ;; INC LR7 4 ;; LD.MASK LR7 {{ cr.masks }} ;;
{% endif %}
{% macro realign(format, temp_ds) %}
    SET LR11 LR5 ; SET LR15 LR6 ; SET LR4 LR10 ;;
    INC LR4 11 ;;
    ACTIVATE.QUANTIZE identity {{ temp_ds }} {{ format }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    SET LR4 LR13 ; SET LR5 LR13 ; SET LR6 LR13 ;;
    SET LR7 LR13 ;; ADDBI LRD4 4 ; ADDBI LRD6 4 ;;
    SET LR4 LR13 ; SET LR6 LR13 ;;
    ADDB LRD4 LR14 ;;
{% for i in range((in0_d3 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ format }} ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% if not loop.last %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;;{% endif %}
{% endfor %}
    SET LR5 LR11 ; SET LR6 LR15 ; SET LR15 CR0 ;;
{% endmacro %}
{% if packed_spatial and not shift_after %}
    BEQ LR14 CR0 packed_aligned ;;
    {{ realign(iq, cr.full ~ '.L') }}
packed_aligned:
{% endif %}
{% if in0_d0 > 1 %}
    {# At the end of a plane, the final tap points to the end of this batch. #}
    BNE LR2 {{ cr.pitch }} activate ;;
    ADD LR15 LR4 CR1 ;;
activate:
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
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB {% if not shift_after %}; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }}{% endif %} ;;
{% if not shift_after %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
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
    {% if not paired %}INC LR4 9 ;;{% endif %}
    {% if not paired %}LD.MULT R0 LR4 {{ cr.neg }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 {{ 5 if fine else 1 }} ; LD.MULT R0 LR4 {{ cr.neg }} {% if not fine %}; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% endif %} ;;
{% if fine %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; DEC LR7 2 ;;
silu_sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_sample ;;
{% else %}
{# On the paired path, preload the averaging coefficient in R1 while R0
   still supplies the sample step; fetch scratch row zero on the last sample. #}
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% if paired and loop.first %}; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.neg }}{% elif paired and loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
{% endif %}
    {% if not paired %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {% endif %}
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
    MULT.RC.VE LR0 {{ 'LR11' if paired else 'LR0' }} 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; {{ 'SET LR1 CR1' if paired and loop.first else 'INC LR1 1' }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% elif paired %}; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; SET LR6 LR12 ; DEC LR5 2 ; LD.MULT R0 LR5 {{ cr.b }} ; BLT.S LR2 {{ cr.pitch }} tile {% endif %};;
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
    SET LR4 CR0 ;; INC LR4 3 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
{% set fn = 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% if shift_after %}
    BEQ LR14 CR0 shifted_store ;;
    {# Anchor the scratch scale above the subnormal range in an unused lane. #}
    SET LR4 CR0 ;; INC LR4 13 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    SET LR7 CR0 ;; INC LR7 127 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR7 {{ ds }} ;;
    {{ realign(oq, ds) }}
shifted_store:
    SET LR4 CR0 ;; INC LR4 13 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ row_ds }} {{ iq }} ; ACC.ADD ;;
    {{ store(fn, row_ds) }}
{% elif spatial4 %}
    SET LR1 LR10 ;; INC LR1 11 ;;
    {{ store(fn, ds, cr.tmp, 'LR1') }}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% for slot in range(4) %}
    SET LR0 LR13 ; SET LR1 LR13 ; SET LR14 LR13 ;;
    SET LR15 LR13 ; SET LR7 CR0 ;; ADDBI LRD0 4 ; ADDBI LRD14 4 ;;
    SET LR0 LR13 ; SET LR14 LR13 ;;
    {% if slot %}ADDBI LRD0 {{ slot * in0_d3 }} ;;{% endif %}
    {% for i in range((in0_d3 + 7) // 8) %}
    MULT.VE LR7 CR1 0 LR7 {{ ds }} {{ oq }} ; ACC.RESHAPE LRD0 LRD14 0 ;;
    {% if not loop.last %}ADDBI LRD0 8 ; ADDBI LRD14 8 ;;{% endif %}
    {% endfor %}
    {{ store(fn, row_ds) }}
    INC LR3 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR15 CR0 ;;
{% elif out0_d3 > 128 and out0_d3 % 128 %}
    BEQ LR11 CR1 tail_chunk ;;
    {{ store(fn, ds) }}
    DEC LR11 1 ; B advance ;;
tail_chunk:
    {{ store(fn, cr.tail ~ '.L') }}
    SET LR11 LR13 ;;
advance:
{% elif not paired %}
    {{ store(fn, ds) }}
{% endif %}
{% if spatial4 %}
    BEQ LR2 LR11 batch_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B tile ;;
{% elif not paired %}
    INC LR3 1 ; BEQ LR2 {{ cr.pitch }} batch_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B tile ;;
{% endif %}
{% if in0_d0 > 1 %}
batch_end:
    BEQ LR15 {{ cr.input_rows }} channel_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B batch ;;
{% endif %}
{{ 'channel_end' if in0_d0 > 1 else 'batch_end' }}:
{% if paired and n > 64 %}
    INC LR9 1 ; INC.MODP2 LR8 CR1 6 ; INC.MODP2 LR13 CR1 7 ;;
    BEQ LR9 {{ cr.n }} done ;;
    BNE LR8 CR0 channel ;;
    INC LR6 {{ k }} ; BNE LR13 CR0 channel ;;
    INC LR5 3 ; B channel ;;
{% else %}
    INC LR9 1 ; INC.MODP2 LR8 CR1 7 ;;
    BEQ LR9 {{ cr.n }} done ;;
    BNE LR8 CR0 same_weights ;;
    INC LR5 1 ; B channel ;;
same_weights:
    {% if paired %}B channel{% else %}DEC LR5 2 ; SET LR6 LR12 ; B channel{% endif %} ;;
{% endif %}
done:
    HALT ;;
