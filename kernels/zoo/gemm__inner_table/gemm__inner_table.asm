{% set chunks = (k + 127) // 128 %}
{# Aggregate pixels into lanes, so each output channel is stored without a transpose. #}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cached = chunks <= 3 %}
{% set slots = ['LR6', 'LR8', 'LR14'] %}
{% macro dot_chunk(next_input, repeat=false, last=false) %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} {% if next_input %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% endif %}{% if repeat %}; DEC LR6 1 ; BLT.S CR1 LR6 dot_more {% endif %}{% if last %}; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR3 1 ; LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ; BLT.S CR1 LR3 dot_pixel {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR9 {{ cr.batches }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR12 {{ cr.channels }} ;;
channel:
{% if cached %}
    {# Hold the bias and all weight chunks for this channel across pixels. #}
    SET LR5 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ;;
    DEC LR5 1 ;;
{% for c in range(chunks) %}
    SET {{ slots[c] }} {{ slots[c - 1] if c else 'CR0' }} ;;
    INC {{ slots[c] }} 128 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} {{ slots[c] }} ;;
{% endfor %}
{% endif %}
{% if not cached %}
    {# Keep the first three weight rows resident across all pixels. #}
    SET LR5 LR11 ;;
    DEC LR5 1 ;;
{% for c in range(3) %}
    SET {{ slots[c] }} {{ slots[c - 1] if c else 'CR0' }} ;;
    INC {{ slots[c] }} 128 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} {{ slots[c] }} ;;
{% endfor %}
    LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ;;
{% endif %}
    SET LR15 CR0 ;;
    INC LR15 {{ (in0_d1 + 63) // 64 }} ;;
dot_tile:
    SET LR4 LR2 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
    INC LR3 {{ [in0_d1, 64] | min }} {% if not cached %}; SET LR5 LR11 {% endif %};;
{% if in0_d1 > 64 and in0_d1 % 64 %}
    BNE LR15 CR1 dot_pixel ;;
    SET LR3 CR0 ;;
    INC LR3 {{ in0_d1 % 64 }} ;;
{% endif %}
dot_pixel:
    {# Accumulate the bias and the dot product into the pixel's lane. #}
{% if cached %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR2 ;;
{% for c in range(chunks) %}
    MULT.RC.VV {{ slots[c] }} R0 0 LR0 {{ ds }} {{ iq }} ; {{ 'AGG.SUM.FIRST' if c == 0 else 'AGG.SUM' }} LR1 {{ ds }} {% if c == 0 %}; INC LR1 1 {% endif %}{% if not loop.last %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% else %}; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR3 1 ; BLT.S CR1 LR3 dot_pixel {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR2 ; SET LR5 LR11 ;;
{% for c in range(3) %}
    MULT.RC.VV {{ slots[c] }} R0 0 LR0 {{ ds }} {{ iq }} ; {{ 'AGG.SUM.FIRST' if c == 0 else 'AGG.SUM' }} LR1 {{ ds }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% if c == 0 %}; INC LR5 2 ; INC LR1 1 {% endif %};;
{% endfor %}
    {% if chunks > 32 %}SET LR6 CR0 ;; INC LR6 {{ chunks - 4 }} ;;{% endif %}
{% if chunks > 32 %}
dot_more:
    {{ dot_chunk(true, true) }}
    {{ dot_chunk(false, last=true) }}
{% else %}
{% for c in range(3, chunks) %}
    {{ dot_chunk(c + 1 < chunks, last=loop.last) }}
{% endfor %}
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;

{% if act_out0 == 'sigmoid' %}
    {# Clamp the half-logit to [-6, 6] before restoring its scale. #}
    SET LR4 LR13 ; LD.MULT R0 LR13 {{ cr.b }} ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
    {# Beyond the negative LUT endpoint GELU is already close to zero. #}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% endif %}
    DEC LR15 1 ;;
    BEQ LR15 CR0 dot_last ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B dot_tile ;;
dot_last:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 {% if cached %}; SET LR11 LR5 {% endif %}; INC LR7 1 ;;
    INC LR11 {{ 1 if cached else chunks }} ;;
    DEC LR12 1 ; SUB LR2 LR2 {{ cr.batch_span }} ;;
    BLT.S CR0 LR12 channel ;;
    SET LR11 CR0 ; SET LR7 CR0 ; ADD LR2 LR2 {{ cr.batch_span }} ;;
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
