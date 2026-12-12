{% set chunks = (s0_k + 127) // 128 %}
{% set cached = chunks <= 2 %}
{% set pack = [out0_d3, 128 // out0_d2] | min %}
{% set tail = out0_d3 % pack %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro limit(count) %}
{% set stop = count - 2 %}
{% if count > 1 and stop != 0 %}
    {{'INC' if stop > 0 else 'DEC'}} LR14 {{stop | abs}} ;;
{% endif %}
{% endmacro %}

{# A packed output row follows the producer's x-major pixel order. #}
{% macro dots(prefetch, branch='') %}
{% if not cached %}
    SET LR10 LR15 ;;
    INC LR10 1 ;;
{% endif %}
{% for c in range(chunks) %}
{% for d in range(2) %}
{% if not cached %}
    LD.MULT.CYCLIC LR10 {{cr.w}} LR0 ; INC LR10 1 ;;
{% endif %}
    MULT.RC.VV {{'LR' ~ (8+2*c+d) if cached else 'LR0'}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR13 {{full}}{% if c == 0 and d == 0 %} ; INC LR13 1{% endif %}{% if d == 1 and (prefetch or c < chunks-1) %} ; LD.MULT R0 LR7 {{cr.in0}} ; INC LR7 1{% endif %}{% if c == chunks-1 and d == 1 %}{{branch}}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro row(tag, count, ds) %}
    LD.MULT R0 LR4 {{cr.in1}} ; SET LR13 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR15 {{cr.w}} ; DEC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT R0 LR1 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT R0 LR7 {{cr.in0}} ; INC LR7 1 ;;
{% if count > 1 %}
{{tag}}_pixel:
    {{ dots(true, ' ; BLT.S LR13 LR14 ' ~ tag ~ '_pixel') }}
{% endif %}
    {{ dots(false) }}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR8 CR0 ; SET LR4 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
{% if cached %}
    INC LR9 128 ; INC LR10 128 ;;
    INC LR10 128 ; INC LR11 128 ;;
    INC LR11 128 ;;
    INC LR11 128 ;;
{% endif %}
    SET LR12 CR0 ; SET LR3 {{cr.batches}} ;;
    DEC LR12 1 ;;
batch:
    SET LR2 {{cr.s0_n}} ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
channel:
    SET LR7 LR12 ; SET LR6 {{cr.regular}} ;;
{# Weight pointer LR5 points just before the channel's bias. #}
{% if cached %}
{% for c in range(2*chunks) %}
    LD.MULT.CYCLIC LR5 {{cr.w}} LR{{8+c}} ; INC LR5 {{3 if loop.first else 1}} ;;
{% endfor %}
    DEC LR5 {{2*(chunks+1)}} ;;
{% endif %}
    SET LR15 LR5 ; SET LR1 LR5 ; SET LR14 CR0 ;;
    INC LR15 1 ; INC LR1 2 ;;
    {{ limit(out0_d2 * pack) }}
regular_row:
    {{ row('regular', out0_d2 * pack, cr.main_ds) }}
    DEC LR6 1 ; BNE LR6 CR1 regular_row ;;
{% if tail %}
    SET LR14 CR0 ;;
    {{ limit(out0_d2 * tail) }}
    {{ row('tail', out0_d2 * tail, cr.tail_ds) }}
{% endif %}
    INC LR5 {{2*(chunks + 1)}} ; DEC LR2 1 ; BNE LR2 CR1 channel ;;
    ADD LR12 LR12 {{cr.plane}} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
