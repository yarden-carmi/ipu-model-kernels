{% if true %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
tile:
    LD.MULT R0 LR6 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 LR2 ; SET LR9 CR1 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ; ADD LR8 LR8 {{ cr.pitch }} ;;
{% if k > 1 %}
tap:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ; ADD LR8 LR8 {{ cr.pitch }} ; BLT.S LR9 {{ cr.dot_chunks }} tap ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR6 1 ;;
    SET LR4 CR0 ;;
    INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% if act_out0 == 'gelu' %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR10 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ;;
{% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
{% for i in range(6) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
{% endfor %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
{% endif %}
    BEQ LR6 {{ cr.tiles }} last_tile ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'gelu' else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'gelu' else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR3 1 ; INC LR1 1 ;;
    INC.MODP2 LR3 CR0 7 ;;
    BNE LR3 CR0 no_wrap ;;
    INC LR2 1 ;;
no_wrap:
    BLT.S LR1 LR14 row ;;
    HALT ;;
{% elif false %}
{% set c = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR12', 'LR13', 'LR14'] %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; DEC LR5 1 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 128 ; INC LR13 128 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 128 ;;
    INC LR14 255 ;;
    INC LR14 1 ;;
    SET LR11 CR0 ;;
    INC LR11 127 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ; INC LR1 1 ;;
{% endfor %}
    SET LR9 CR0 ;;
batch_new:
    SET LR15 CR0 ; SET LR8 {{ cr.n }} ; SET LR9 CR0 ;;
    DEC LR15 1 ;;
    DEC LR9 1 ;;
feature_new:
    SET LR3 LR10 ; SET LR7 {{ cr.pitch }} ;;
{% if c <= 4 %}
{% for slot in slots[:c] %}
    LD.MULT.CYCLIC LR15 {{ cr.w }} {{ slot }} ; INC LR15 1 ;;
{% endfor %}
{% endif %}
tile_new:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
position_new:
{% if c <= 4 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% for slot in slots[:c] %}
    MULT.RC.VV {{ slot }} R{{ loop.index0 % 2 }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if loop.first %} ; INC LR6 1{% endif %}{% if loop.last %} ; DEC LR7 1{% else %} ; LD.MULT R{{ (loop.index0 + 1) % 2 }} LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% endfor %}
{% else %}
    SET LR4 LR15 ; SET LR1 CR0 ; INC LR6 1 ;;
chunk_new:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if c > 4 %} ; INC LR1 1{% endif %} ;;
    BLT.S LR1 {{ cr.dot_chunks }} chunk_new ;;
    DEC LR7 1 ;;
{% endif %}
    BEQ LR7 CR0 store_new ;;
    BLT.S LR6 LR11 position_new ;;
store_new:
{% if c > 4 %}
    BNE LR7 CR0 keep_weight_base ;;
    SET LR15 LR4 ;;
keep_weight_base:
{% endif %}
{% if bias %}
    LD.MULT R0 LR9 {{ cr.b }} ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR9 1 ;;
{% endif %}
    SET LR4 CR0 ;;
    INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% if out0_d1 > 128 and out0_d1 % 128 %}
    BEQ LR7 CR0 store_tail_new ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B stored_new ;;
store_tail_new:
{% endif %}
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% if out0_d1 > 128 and out0_d1 % 128 %}stored_new:{% endif %}
    BNE LR7 CR0 tile_new ;;
    DEC LR8 1 ; INC LR9 1 ;;
    BNE LR8 CR0 feature_new ;;
    SET LR10 LR3 ;;
{% if in0_d0 > 1 %}
    DEC {{ cr.in0_d0 }} 1 ; BNE {{ cr.in0_d0 }} CR1 batch_new ;;
{% endif %}
    HALT ;;
{% else %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = (cr.tail if out0_d3 <= 128 else cr.full) ~ '.L' %}
{% set paired = act_out0 == 'silu' and in0_d0 == 1 and out0_d3 in [64, 128] and k % 2 == 0 and k <= 64 %}
{% set samples = 4 if paired else 32 %}
{# Paired weights wrap every 64 output channels; the bias rows still hold 128. #}
{% set bias_idx = 'LR8' if n <= 64 else 'LR13' %}
{% set parts = 2 if act_out0 == 'silu' and out0_d3 >= 64 else 3 %}
{% macro mac(op, extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro offset(r, value) %}
    SET {{ r }} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
        {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
        {% if (value // (2**bit)) % 2 %}INC {{ r }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if act_out0 == 'hardswish' %}
    {# Seed the extra row read by the hardswish sample reduction. #}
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
    SET LR2 CR0 {% if not paired %}; SET LR11 LR13 {% endif %} ;;
{% if paired %}    LD.MULT R0 LR5 {{ cr.b }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
{% endif %}
tile:
{% if paired %}
    {# Bias and the first input are preloaded at batch entry or during
       the preceding tile. The second bias word loads the first weight. #}
    MULT.EE {{ bias_idx }} CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.b }} ; SET LR4 LR2 ; SET LR1 CR0 ;;
    MULT.EE {{ bias_idx }} CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR1 128 ; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }} ;;
{% for p in range(k // 2) %}
    {% set a, b = ('LR10', 'LR14') if p % 2 == 0 else ('LR0', 'LR1') %}
    {% set c = 'LR0' if p % 2 == 0 else 'LR10' %}
    MULT.RC.VE {{ a }} LR11 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ b }} ;;
    MULT.RC.VE {{ b }} LR15 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE {{ a }} LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ c }}{% else %}; SET LR4 CR0{% endif %} ;;
    MULT.RC.VE {{ b }} LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }}{% else %}; INC LR2 1 ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }}{% endif %} ;;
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
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
    {{ mac('ACC.ADD', '; DEC LR7 1 ; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S CR0 LR7 tap ;;
{% endif %}
    {{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}
    {% if parts == 3 %}{{ mac('ACC.ADD', '; ' ~ ld_weight() ~ ' ; INC LR6 1') }}{% endif %}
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
    {% if not paired %}INC LR4 9 ;;{% endif %}
    {% if not paired %}LD.MULT R0 LR4 {{ cr.neg }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} {% if paired %}; SET LR1 CR0{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 {{ 5 if fine else 1 }} ; LD.MULT R0 LR4 {{ cr.neg }} {% if not fine %}; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% endif %} ;;
{% if fine %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; DEC LR7 2 ;;
silu_sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_sample ;;
{% else %}
{# Prefetch the next tile into a cyclic slot independent of sample scratch. #}
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% if paired and loop.first %}; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.neg }}{% elif paired and loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0{% elif paired %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10{% endif %} ;;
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
    SET LR11 LR13 ;;
advance:
{% elif not paired %}
    {{ store(fn, ds) }}
{% endif %}
{% if not paired %}
    INC LR3 1 ; BEQ LR2 {{ cr.pitch }} batch_end ;;
    SET LR6 LR12 ; DEC LR5 2 ; B tile ;;
{% endif %}
{% if in0_d0 > 1 %}
batch_end:
    BEQ LR15 {{ cr.input_rows }} channel_end ;;
    {# Rows are stored NCHW even though the weight stream is channel-major. #}
    {{ offset('LR4', (n - 1) * out0_d2 * ((out0_d3 + 127) // 128)) }}
    ADD LR3 LR3 LR4 ;;
    SET LR6 LR12 ; DEC LR5 2 ; B batch ;;
{% endif %}
{{ 'channel_end' if in0_d0 > 1 else 'batch_end' }}:
{% if in0_d0 > 1 %}
    {{ offset('LR4', (in0_d0 - 1) * n * out0_d2 * ((out0_d3 + 127) // 128)) }}
    SUB LR3 LR3 LR4 ;;
{% endif %}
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
{% endif %}
