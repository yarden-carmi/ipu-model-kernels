{% set q = cr.qf_in0 ~ '.L' %}
{% set root = cr.root_qf ~ '.L' %}
{% set scalar = cr.root_qf ~ '.H' %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% set tiles = cr.tile_wrap ~ '.L' %}

{# One packed query load serves all K positions in its row. The key
   vector is prefetched into the cyclic slot while the previous one runs. #}
{% macro mac(ds, op, extra='') %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }} {{ extra }} ;;
{% endmacro %}
{% macro dot(tag, ds, next) %}
{{ tag }}:
    SET LR7 LR2 ; ADD LR8 LR3 LR6 ; SET LR10 LR13 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; SUB LR9 LR5 LR14 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
{% for first in [true, false] %}
{% if not first %}
{{ tag }}_group:
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; SUB LR9 LR5 LR14 ;;
    ADD LR8 LR8 {{ tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
{% endif %}
{% for i in range(pack) %}
{% set op = 'ADD.FIRST' if first and loop.first else 'ADD' %}
{% if loop.last %}
{{ mac(ds, op, '; ADD LR9 LR9 LR14 ; DEC LR10 1 ; BGT.S LR10 CR1 ' ~ tag ~ '_group') }}
{% else %}
{{ mac(ds, op, '; ADD LR8 LR8 ' ~ tiles ~ ' ; LD.MULT.CYCLIC LR8 ' ~ cr.in1 ~ ' LR0 ; ADD LR9 LR9 LR14') }}
{% endif %}
{% endfor %}
{% if first %}    B {{ tag }}_store ;;{% endif %}
{% endfor %}
{{ tag }}_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.logits }} LR6 ; B {{ next }} ;;
{% endmacro %}

{% macro lut(table) %}
    SUB LR8 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% endmacro %}

{% macro reduce(tag, base, fmt, op, finish) %}
    SET LR8 LR0 ; LD.MULT R0 LR8 {{ base }} ; BEQ LR8 LR11 {{ tag }}_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; AGG.{{ op }}.FIRST LR0 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ base }} ;;
    B {{ tag }}_check ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; AGG.{{ op }} LR0 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ base }} ;;
{{ tag }}_check:
    BLT.S LR8 LR11 {{ tag }}_loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ fmt }} ; AGG.{{ op }} LR0 {{ tail }} ; {{ finish }} ; B {{ tag }}_done ;;
{{ tag }}_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ fmt }} ; AGG.{{ op }}.FIRST LR0 {{ tail }} ; {{ finish }} ;;
{{ tag }}_done:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; SET LR11 {{ tiles }} ;;
    DEC LR11 1 ;;
head:
    SET LR1 LR14 ;;
query:
    SET LR6 CR0 ;;
tile_select:
    BEQ LR6 LR11 dot_tail ;;
{{ dot('dot_full', full, 'tile_next') }}
tile_next:
    INC LR6 1 ; B tile_select ;;
{{ dot('dot_tail', tail, 'softmax') }}
softmax:
    SET LR6 CR0 ; SET LR7 {{ tiles }} ;;
    INC LR6 128 ;;
{{ lut(cr.lut_exp2) }}
{{ reduce('max', cr.logits, q, 'MAX', 'ACTIVATE.QUANTIZE identity ' ~ scalar ~ ' ' ~ q ~ ' ' ~ cr.logits ~ ' LR7') }}
    SET LR8 LR0 ; LD.MULT R1 LR7 {{ cr.logits }} ;;
    LD.MULT R0 LR8 {{ cr.logits }} ; BEQ LR8 LR11 exp_tail ;;
{% for last in [false, true] %}
{% set ds = tail if last else full %}
exp_{{ 'tail' if last else 'loop' }}:
    MULT.EE LR6 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR8 ;;
{% if not last %}
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.logits }} ;;
    BLT.S LR8 LR11 exp_loop ;;
{% endif %}
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
{{ reduce('sum', cr.roots, root, 'SUM', 'ACTIVATE.QUANTIZE reciprocal ' ~ scalar ~ ' ' ~ root ~ ' ' ~ cr.logits ~ ' LR7') }}
    SET LR8 LR0 ; LD.MULT R1 LR7 {{ cr.logits }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.roots }} LR0 ; BEQ LR8 LR11 norm_tail ;;
{% for last in [false, true] %}
{% set ds = tail if last else full %}
norm_{{ 'tail' if last else 'loop' }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST {% if not last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.roots }} LR0 {% endif %} ;;
    # Flush the exp2 unit's tiny positive floor without changing normal probabilities.
    MULT.EE LR6 {{ cr.epsilon }} 0 LR0 {{ ds }} {{ root }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ 'relu' if act == 'identity' else act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% if not last %}    BLT.S LR8 LR11 norm_loop ;;{% endif %}
{% endfor %}
    ADD LR2 LR2 LR13 ; BEQ LR2 {{ cr.tile_wrap }}.H wrap_query ;;
    B next_query ;;
wrap_query:
    SET LR2 CR0 ; INC LR5 1 ;;
next_query:
    DEC LR1 1 ; BGT.S LR1 CR1 query ;;
    ADD LR3 LR3 LR12 ; DEC LR15 1 ; BGT.S LR15 CR1 head ;;
    HALT ;;
