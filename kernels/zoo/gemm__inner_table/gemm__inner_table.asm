{% set chunks = (k + 127) // 128 %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cached = chunks <= 3 %}
{% set slots = ['LR6', 'LR8', 'LR14'] %}
{# The longer-dot path retains three weight rows; the remaining weight and
   input loads occupy separate words because a bundle has one load slot.
   The dot-product reduction produces pixel lanes directly: retaining that
   output layout avoids a separate transpose and its staging traffic. #}
{% macro dot_chunk(next_input, repeat=false, last=false) %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} {% if next_input %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% endif %}{% if repeat %}; DEC LR6 1 ; BLT.S CR1 LR6 dot_more {% endif %}{% if last %}; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR3 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR9 {{ cr.batches }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR7 CR0 ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
    SET LR12 {{ cr.channels }} ;;
channel:
{% if not cached and chunks <= 32 %}
    SET LR5 LR11 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR14 CR0 ;;
    INC LR6 128 ; INC LR8 128 ; INC LR14 128 ;;
    INC LR8 128 ; INC LR14 128 ;;
    INC LR14 128 ; DEC LR5 1 ;;
{% for c in range(3) %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} {{ slots[c] }} ; INC LR5 1 ;;
{% endfor %}
{% endif %}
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
    SET LR15 CR0 ;;
{% for i in range(((in0_d1 + 63) // 64 + 99) // 100) %}
    INC LR15 {{ [100, (in0_d1 + 63) // 64 - i * 100] | min }} ;;
{% endfor %}
dot_tile:
{% if cached and act_out0 != 'sigmoid' and n >= 96 %}
    LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ;;
{% endif %}
    SET LR4 LR2 ; SET LR1 CR0 ; SET LR3 CR0 {% if chunks <= 32 %}; LD.MULT R0 LR2 {{ cr.in0 }} {% endif %};;
{% if not cached and chunks <= 32 %}
    SET LR5 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ;;
{% endif %}
    INC LR3 {{ [in0_d1, 64] | min }} ;;
{% if in0_d1 > 64 and in0_d1 % 64 %}
    BNE LR15 CR1 dot_init ;;
    SET LR3 CR0 ;;
    INC LR3 {{ in0_d1 % 64 }} ;;
{% endif %}
{% if in0_d1 > 64 and in0_d1 % 64 %}
dot_init:
    SET LR4 LR4 ;;
{% endif %}
{% if cached %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% endif %}
dot_pixel:
    {# Accumulate the bias and the dot product into the pixel's lane. #}
{% if cached %}
{% for c in range(chunks) %}
    MULT.RC.VV {{ slots[c] }} R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} {% if not loop.last %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% else %}; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR3 1 {% endif %};;
{% endfor %}
{% else %}
{% if chunks <= 32 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR1 {{ cr.tail }}.H ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 3 ;;
{% for c in range(3) %}
    MULT.RC.VV {{ slots[c] }} R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endfor %}
{% for c in range(3, chunks) %}
    {% if c > 3 %}LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} {% if not loop.last %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% else %}; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} {% endif %};;
{% endfor %}
{% else %}
    SET LR5 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR1 {{ cr.tail }}.H ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR5 1 {% if chunks > 32 %}; SET LR6 CR0 {% endif %};;
    {% if chunks > 32 %}INC LR6 {{ chunks - 1 }} ;;{% endif %}
{% if chunks > 32 %}
dot_more:
    {{ dot_chunk(true, true) }}
    {{ dot_chunk(false, last=true) }}
{% else %}
{% for c in range(chunks) %}
    {{ dot_chunk(c + 1 < chunks, last=loop.last) }}
{% endfor %}
{% endif %}
{% endif %}
{% endif %}
    SET LR4 LR2 ; INC LR1 1 {% if cached %}; LD.MULT R0 LR2 {{ cr.in0 }} {% endif %}{% if not cached and chunks <= 32 %}; SET LR5 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 {% endif %}; BLT.S CR0 LR3 dot_pixel ;;

{% if act_out0 == 'sigmoid' %}
    {# Clamp the half-logit to [-6, 6] before restoring its scale. #}
    SET LR4 LR13 ; LD.MULT R0 LR13 {{ cr.b }} ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ; DEC LR15 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
    {# Beyond the negative LUT endpoint GELU is already close to zero. #}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; DEC LR15 1 ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 4 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %};;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
{% endif %}
{% endif %}
    BEQ LR15 CR0 dot_last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B dot_tile ;;
dot_last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% if not cached and chunks <= 32 %}
    INC LR10 1 ; INC LR11 {{ chunks }} ; INC LR7 1 ;;
    DEC LR12 1 ; SUB LR2 LR2 {{ cr.batch_span }} ;;
{% else %}
    INC LR10 1 ; SET LR11 LR5 ; INC LR7 1 ;;
    INC LR11 1 ; DEC LR12 1 ; SUB LR2 LR2 {{ cr.batch_span }} ;;
{% endif %}
    BLT.S CR0 LR12 channel ;;
    SET LR11 CR0 ; SET LR7 CR0 ; ADD LR2 LR2 {{ cr.batch_span }} ;;
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
