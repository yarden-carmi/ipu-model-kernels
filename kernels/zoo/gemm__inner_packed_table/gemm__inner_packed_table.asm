{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set paired = false %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(30, -1, -1) if value // (2 ** bit) % 2 or value >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if value // (2 ** bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro mac(op, extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro blend() %}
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
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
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
    SET LR2 CR0 {% if not paired %}; SET LR11 LR13 {% endif %} ;;
tile:
{% set input_group_rows = 4 * ((9 * in0_d3 + 511) // 512) %}
{% set input_pitch_rows = ((in0_d2 + 8) // 9) * input_group_rows %}
{% set normal_padding = input_group_rows - (9 * in0_d3 + 127) // 128 %}
{% set last_padding = input_group_rows - (((in0_d2 - 1) % 9 + 1) * in0_d3 + 127) // 128 %}
{% if normal_padding or last_padding %}
    {{ number('LR4', input_pitch_rows - input_group_rows) }}
    BLT.S LR4 LR2 skip_last_check ;;
    {{ number('LR4', normal_padding) }}
    B skip_check ;;
skip_last_check:
    {{ number('LR4', last_padding) }}
skip_check:
    BLT.S LR4 LR11 compute_tile ;;
    {{ number('LR4', 3 * k) }}
    ADD LR6 LR12 LR4 ;;
    INC LR5 2 ; INC LR2 1 ;;
{% if in0_d0 > 1 %}
    BNE LR2 {{ cr.pitch }} skip_batch_ready ;;
    {{ number('LR4', k * input_pitch_rows) }}
    ADD LR15 LR15 LR4 ;;
skip_batch_ready:
{% endif %}
    B store_zero ;;
compute_tile:
{% endif %}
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
    MULT.RC.VE {{ b }} LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if p >= 3 %}; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }}{% elif not loop.last %}; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }}{% else %}; INC LR2 1 ; SET LR1 CR0 ; SET LR4 CR0 {% endif %} ;;
    {% if p >= 3 %}
    MULT.RC.VE {{ a }} LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }}{% endif %} ;;
    MULT.RC.VE {{ b }} LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if loop.last %}; INC LR2 1 ; SET LR1 CR0 ; SET LR4 CR0 {% endif %} ;;
    {% endif %}
{% endfor %}
{% else %}
    {# Consume each bias component while loading the next; load the first input on the last component. #}
    LD.MULT R0 LR5 {{ cr.b }} ; ADD LR4 LR2 LR15 ; SET LR7 {{ cr.k }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ; DEC LR7 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% macro ld_weight() -%}
    LD.MULT R0 LR6 {{ cr.w }}
{%- endmacro %}
    {{ ld_weight() }} ; INC LR6 1 ;;
{% if k > 1 %}
tap:
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1 ; ADD LR4 LR4 ' ~ cr.pitch) }}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {{ mac('ACC.ADD', '; DEC LR7 1 ; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S CR0 LR7 tap ;;
{% endif %}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {{ mac('ACC.ADD') }}
    INC LR2 1 ;;
{% endif %}
{% if in0_d0 > 1 %}
    {# At the end of a plane, the final tap points to the end of this batch. #}
    BNE LR2 {{ cr.pitch }} activate ;;
    ADD LR15 LR4 CR1 ;;
activate:
{% endif %}
{% if act_out0 == 'hardswish' %}
    SET LR1 LR10 ;; INC LR1 7 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ;;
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
    SET LR7 LR10 ;; INC LR7 3 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    SET LR1 LR10 ;; INC LR1 7 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    SET LR4 CR0 ;; INC LR4 19 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    {{ blend() }}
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
{% for i in range(15 if paired else 31) %}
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
    {{ blend() }}
    INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
    {% if false %}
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
{% for i in range(16 if paired else 32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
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
{% if act_out0 == 'silu' and out0_d3 <= 16 %}
    SET LR4 CR0 ;; INC LR4 {{ 11 if out0_d3 > 8 else 15 }} ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    {% if out0_d3 > 8 %}INC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;{% endif %}
{% endif %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% set group_rows = 4 * ((9 * out0_d3 + 511) // 512) %}
{% set last_pixels = ((out0_d2 - 1) % 9 + 1) * out0_d3 %}
{% set normal_pixels = 9 * out0_d3 %}
{% set pitch_rows = ((out0_d2 + 8) // 9) * group_rows %}
    {{ number('LR4', pitch_rows - group_rows) }}
    BLT.S LR4 LR2 store_last_group ;;
    {{ number('LR4', group_rows - (normal_pixels + 127) // 128) }}
    BLT.S LR11 LR4 store_zero ;;
    BEQ LR11 LR4 store_zero ;;
{% if normal_pixels % 128 %}
    INC LR4 1 ;; BEQ LR11 LR4 store_normal_tail ;;
{% endif %}
    B store_full ;;
store_last_group:
    {{ number('LR4', group_rows - (last_pixels + 127) // 128) }}
    BLT.S LR11 LR4 store_zero ;;
    BEQ LR11 LR4 store_zero ;;
{% if last_pixels % 128 %}
    INC LR4 1 ;; BEQ LR11 LR4 store_last_tail ;;
{% endif %}
store_full:
    {{ store(fn, cr.full ~ '.L') }}
    B stored ;;
{% if normal_pixels % 128 %}
store_normal_tail:
    {{ store(fn, cr.tail ~ '.L') }}
    B stored ;;
{% endif %}
{% if last_pixels % 128 %}
store_last_tail:
    {{ store(fn, cr.tail ~ '.H') }}
    B stored ;;
{% endif %}
store_zero:
    {{ store(fn, cr.empty ~ '.L') }}
stored:
    DEC LR11 1 ;; BNE LR11 CR0 group_ready ;;
    SET LR11 LR13 ;;
group_ready:
    INC LR3 1 {% if paired %}; SET LR1 CR0 {% endif %} ; BEQ LR2 {{ cr.pitch }} batch_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B tile ;;
{% if in0_d0 > 1 %}
batch_end:
    BEQ LR15 {{ cr.input_rows }} channel_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B batch ;;
{% endif %}
{{ 'channel_end' if in0_d0 > 1 else 'batch_end' }}:
    INC LR9 1 ; INC.MODP2 LR8 CR1 7 ;;
    {{ number('LR4', n) }}
    BEQ LR9 LR4 done ;;
    BNE LR8 CR0 same_weights ;;
    INC LR5 1 ; B channel ;;
same_weights:
    DEC LR5 2 ; SET LR6 LR12 ; B channel ;;
done:
    HALT ;;
