{# The inherited view visits backing offsets b + d0*(y+out0_d1*x).
   The tile's view height and its backing height need not agree.
   Track the backing column and height alongside its packed row and lane. #}
{% set h = in0_d1 %}
{% set w = in0_d2 %}
{% set x_step = in0_d0 * out0_d1 %}
{% set batch_words = h * w %}
{% set padded = ((batch_words + 127) // 128) * 128 %}
{% macro delta(reg, n) %}{% if n > 0 %}INC {{ reg }} {{ n }} ; {% elif n < 0 %}DEC {{ reg }} {{ -n }} ; {% endif %}{% endmacro %}
{% macro digit(reg, n) %}
{% for group in range(n // 2040) %}
{% for part in range(8) %}INC {{ reg }} 255 ;;{% endfor %}
{% endfor %}
{% for part in range((n % 2040) // 255) %}INC {{ reg }} 255 ;;{% endfor %}
{% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}
{% endmacro %}
{% macro advance(n, tag, gather=false) %}
{% set dc = n % w %}
{% set dy = (n // w) % h %}
{% set words = dc*h + dy + (n // batch_words)*padded %}
{% if n != x_step and words // 128 > 255 %}
    SET LR7 CR0 ;;
{% for bit in range(18, -1, -1) %}
{% if (words // 128) >= 2 ** bit %}
    ADD LR7 LR7 LR7 ;;
{% if (words // 128) // (2 ** bit) % 2 %}INC LR7 1 ;;{% endif %}
{% endif %}
{% endfor %}
    ADD LR4 LR4 LR7 ;;
{% endif %}
{% if dc > 255 %}{{ digit('LR2', dc) }}{% endif %}
{% if dy > 255 %}{{ digit('LR3', dy) }}{% endif %}
    {% if gather %}MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; {% endif %}{% if dc <= 255 %}{{ delta('LR2', dc) }}{% endif %}{% if dy <= 255 %}{{ delta('LR3', dy) }}{% endif %}{% if n == x_step %}ADD LR4 LR4 {{ cr.x_rows }} ; {% elif words // 128 <= 255 %}{{ delta('LR4', words // 128) }}{% endif %} NOP ;;
    {{ delta('LR5', words % 128) }}{% if dc %}BLT.S LR2 {{ cr.input_dims }}.L {{ tag }}_col ;;
    SUB LR2 LR2 {{ cr.input_dims }}.L ; INC LR3 1 ; ADD LR4 LR4 {{ cr.col_rows }} ;;
    {{ delta('LR5', (1-batch_words) % 128) }} NOP ;;
{{ tag }}_col:
{% else %}NOP ;;{% endif %}
{% if dc or dy %}
    BLT.S LR3 {{ cr.input_dims }}.H {{ tag }}_normalize ;;
    SUB LR3 LR3 {{ cr.input_dims }}.H ; ADD LR4 LR4 {{ cr.height_rows }} ; {{ delta('LR5', (padded-h) % 128) }} NOP ;;
{% endif %}
{{ tag }}_normalize:
{# A normalized cursor plus at most three lane remainders needs at most three carries. #}
{% for carry in range(1 + (1 if dc else 0) + (1 if dc or dy else 0)) %}
    BLT.S LR5 LR15 {{ tag }}_ready ;;
    DEC LR5 128 ; INC LR4 1 ;;
{% endfor %}
{{ tag }}_ready:
{% endmacro %}
{% macro add_row(mask, width, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    INC LR7 {{ width }} ;;
{{ tag }}_gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ advance(x_step, tag ~ '_step', true) }}
    INC LR6 1 ;;
    BLT.S LR6 LR7 {{ tag }}_gather ;;
    MULT.VE LR15 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR15 128 ;;
batch:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ; BEQ LR9 CR0 row ;;
batch_origin:
    {{ advance(1, 'origin') }}
    INC LR14 1 ;;
    BLT.S LR14 LR9 batch_origin ;;
row:
    SET LR10 LR2 ; SET LR11 LR3 ; SET LR12 LR4 ;;
    SET LR13 LR5 ; SET LR14 CR0 ;;
{% set full_rows = (out0_d2 - 1) // 128 %}
{% if full_rows %}
chunk:
    {{ add_row(cr.full ~ '.L', 128, 'full') }}
    INC LR14 1 ;;
    SET LR7 CR0 ;;
    INC LR7 {{ full_rows }} ;;
    BLT.S LR14 LR7 chunk ;;
{% endif %}
    {{ add_row(cr.tail ~ '.L', (out0_d2 - 1) % 128 + 1, 'tail') }}
    SET LR2 LR10 ; SET LR3 LR11 ; SET LR4 LR12 ;;
    SET LR5 LR13 ; INC LR8 1 ;;
    {{ advance(in0_d0, 'next_row') }}
    BLT.S LR8 {{ cr.output_dims }}.L row ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.output_dims }}.H batch ;;
    HALT ;;
