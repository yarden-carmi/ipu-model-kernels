{% set f = cr.masks ~ '.L' %}
{% set one = cr.masks ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% macro number(r, x) %}
    SET {{ r }} CR0 ;;
{% if x <= 127 %}
{% if x %}    INC {{ r }} {{ x }} ;;{% endif %}
{% else %}
{% for bit in range(x.bit_length()-1, -1, -1) %}
    ADD {{ r }} {{ r }} {{ r }} ;;
{% if (x // 2**bit) % 2 %}    INC {{ r }} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro clear(q=qi) %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{# Stream weights in output-channel order, reducing K lanes into the destination lane. #}
{% macro dot(label, input) %}
    LD.MULT R0 LR3 {{ cr.w }} ; SET LR2 {{ input }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR5 {{ one }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1{% if chunks > 32 %} ; SET LR4 CR0{% endif %} ;;
{% if chunks <= 32 %}
{% for j in range(chunks) %}
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR2 1 ; INC LR3 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
    INC LR4 {{ chunks - 1 }} ;;
{% if chunks > 1 %}
    DEC LR4 1 ;;
{{ label }}_k:
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR2 1 ; INC LR3 1 ; DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BNE LR4 CR0 {{ label }}_k ;;
{% endif %}
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR2 1 ; INC LR3 1 ;;
{% endif %}
{% endmacro %}
{% macro store(out, act, ds=f) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr['qf_' ~ out] }}.L {{ 'CR0' if out == 'out0' else cr[out] }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{# Keep the first two K chunks resident across channels. The third cyclic
   slot streams the rest, while the regular register carries weights. #}
{% macro prime(input) %}
    SET LR4 CR0 ; SET LR2 {{ input }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR4 128 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ;;
    ADD LR9 LR4 LR4 ;;
{% endmacro %}
{% macro resident_dot(input, finish='') %}
    LD.MULT R0 LR3 {{ cr.w }} ; SET LR2 {{ input }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR5 {{ one }} ; INC LR3 1 ; INC LR2 2 ; LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
{% if chunks == 2 %}
    MULT.RC.VV LR4 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR3 1{{ finish }} ;;
{% else %}
    MULT.RC.VV LR4 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ;;
{% for j in range(2, chunks) %}
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR5 {{ f }} ; INC LR3 1 ; INC LR2 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9{% else %}{{ finish }}{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro project(block, live) %}
    SET LR5 CR0 ; SET LR6 LR11 ; SET LR3 CR0 ;;
    {{ number('LR8', n-1) }}
{% if live == 1 and 2 <= chunks <= 32 %}
    {{ prime('LR6') }}
{{ block }}_channel:
    {% set write = ' ; ACTIVATE.QUANTIZE ' ~ (act_out0 | default('identity')) ~ ' ' ~ one ~ ' ' ~ cr.qf_out0 ~ '.L CR0 LR1 ; INC LR1 1' %}
    {{ resident_dot('LR6', write) }}
    DEC LR8 1 ; BNE LR8 CR0 {{ block }}_channel ;;
{% else %}
    {% if live < 128 and live != 1 %}{{ clear() }}{% endif %}
{{ block }}_channel:
    {{ number('LR7', live-1) }}
{{ block }}_row:
    {{ dot(block, 'LR6') }}
    SET LR6 LR2 ; INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR0 {{ block }}_row ;;
    {{ store('out0', act_out0 | default('identity'), one if live == 1 else f) }}
    SET LR5 CR0 ; SET LR6 LR11 ; DEC LR8 1 ; BNE LR8 CR0 {{ block }}_channel ;;
{% endif %}
    SET LR11 LR2 ;;
{% endmacro %}
{# Keep the 64 live lanes of each key row in its own half of the output;
   history loads in these words are for the following multiply. #}
{% macro history_word(src, dst, act, q, ds, mode, more, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; {% if mode == 'row' %}ACC.ADD.FIRST{% else %}ACC.STRIDE 64 off on {{ 'LR0' if mode == 'low' else 'LR5' }}{% endif %}{% if mode != 'low' %} ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr['qf_' ~ dst] }}.L {{ cr[dst] }} LR1 ; INC LR1 1{% endif %}{% if more %} ; ADD LR9 LR9 LR4 ; LD.MULT R0 LR9 {{ cr[src] }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro cache(id, src, dst, act, batches, heads, history, total, width, packed, start) %}
{% set q = cr['qf_' ~ src] ~ '.L' %}
{% set ds = cr.cache_masks ~ ('.L' if dst == 'out1' else '.H') %}
    SET LR1 CR0 ; SET LR13 CR0 ;;
    DEC LR1 1 ;;
    {{ number('LR14', batches-1) }}
    SET LR11 CR0 ;;
{{ id }}_batch:
    {{ number('LR8', heads-1) }}
    {{ number('LR12', start*(chunks+1)) }}
{{ id }}_head:
    SET LR6 LR13 ; SET LR15 CR0 ;;
    SET LR9 LR11 ;;
    {{ number('LR4', heads) }}
    LD.MULT R0 LR9 {{ cr[src] }} ;;
{% if packed %}
{% if history >= 2 %}
    {{ number('LR5', 2) }}
{% if history // 2 > 1 %}
    {{ number('LR10', history//2-2) }}
{{ id }}_pairs:
    {{ history_word(src, dst, act, q, f, 'low', true) }}
    {{ history_word(src, dst, act, q, f, 'high', true, ' ; DEC LR10 1 ; BNE LR10 CR0 ' ~ id ~ '_pairs') }}
{% endif %}
    {{ history_word(src, dst, act, q, f, 'low', true) }}
    {{ history_word(src, dst, act, q, f, 'high', history % 2) }}
{% endif %}
{% if history % 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.STRIDE 64 off on LR0 ; INC LR15 2 ;;
{% endif %}
{% else %}
{% if history > 1 %}
    {{ number('LR10', history-2) }}
{{ id }}_history:
    {{ history_word(src, dst, act, q, ds, 'row', true, ' ; DEC LR10 1 ; BNE LR10 CR0 ' ~ id ~ '_history') }}
{% endif %}
    {{ history_word(src, dst, act, q, ds, 'row', false) }}
{% endif %}
    {{ number('LR10', total-history-1) }}
{{ id }}_append:
    SET LR3 LR12 ; SET LR5 CR0 ;;
{% if packed %}
    BEQ LR15 CR0 {{ id }}_append_low ;;
    INC LR5 64 ;;
{{ id }}_append_low:
{% endif %}
    {{ number('LR7', width-1) }}
{% if 2 <= chunks <= 32 %}
    {{ prime('LR6') }}
{% endif %}
{{ id }}_feature:
{% if 2 <= chunks <= 32 %}
    {{ resident_dot('LR6') }}
{% else %}
    {{ dot(id, 'LR6') }}
{% endif %}
    INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR0 {{ id }}_feature ;;
{% if packed %}
    BEQ LR15 CR0 {{ id }}_append_half ;;
    {{ store(dst, act) }}
    SET LR15 CR0 ; B {{ id }}_append_step ;;
{{ id }}_append_half:
    INC LR15 2 ;;
{{ id }}_append_step:
{% else %}
    {{ store(dst, act, ds) }}
{% endif %}
    SET LR6 LR2 ; DEC LR10 1 ; BNE LR10 CR0 {{ id }}_append ;;
{% if packed and total % 2 %}
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 off on LR15 ;;
    {{ store(dst, act) }}
{% endif %}
    INC LR11 1 ; SET LR12 LR3 ;;
    DEC LR8 1 ; BNE LR8 CR0 {{ id }}_head ;;
    {{ number('LR9', heads*(history-1)) }}
    ADD LR11 LR11 LR9 ; SET LR13 LR6 ; DEC LR14 1 ; BNE LR14 CR0 {{ id }}_batch ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ;;
    {{ number('LR14', out0_d0-1) }}
projection_batch:
{% if out0_d1 >= 128 %}
    {{ number('LR15', out0_d1//128-1) }}
projection_tile:
    {{ project('full', 128) }}
    DEC LR15 1 ; BNE LR15 CR0 projection_tile ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ project('tail', out0_d1 % 128) }}
{% endif %}
    DEC LR14 1 ; BNE LR14 CR0 projection_batch ;;
    {{ cache('keys', 'in1', 'out1', act_out1 | default('identity'), out1_d0, out1_d1, in1_d2, out1_d2, out1_d3, out1_d3 == 64, n-out1_d1*out1_d3-out2_d1*out2_d3) }}
    {{ cache('values', 'in2', 'out2', act_out2 | default('identity'), out2_d0, out2_d1, in2_d2, out2_d2, out2_d3, false, n-out2_d1*out2_d3) }}
    HALT ;;
