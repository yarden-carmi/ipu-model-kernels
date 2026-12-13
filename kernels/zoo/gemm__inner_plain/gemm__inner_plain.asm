{% set tiles = (out0_d2 + 127) // 128 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set q = cr.q ~ '.L' %}
{% macro mac(ds, lane, prefetch=true) -%}
MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro gemm(tag, ds) %}
    SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% if s0_bias %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endif %}
{% for chunk in range(2 if chunks > 1 else 1) %}
{% set count = (s0_k - 1) % 128 + 1 if loop.last else 128 %}
{% if not loop.last %}
    SET LR12 CR0 ;;
    INC LR12 {{ chunks - 1 }} ;;
chunk_{{ tag }}:
{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% if count > 1 %}
    DEC LR3 1 ; SET LR7 CR0 ;;
    {% if count == 2 %}DEC LR7 1{% else %}INC LR7 {{ count - 3 }}{% endif %} ;;
mac_{{ tag }}_{{ chunk }}:
    {{ mac(ds, 'LR3') }} ; INC LR3 1 ; BLT.S LR3 LR7 mac_{{ tag }}_{{ chunk }} ;;
{% endif %}
    {{ mac(ds, 'LR3', not loop.last) }}{% if count > 1 %} ; INC LR3 1{% endif %}{% if loop.last %} ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in1 }}{% endif %} ;;
{% if not loop.last %}
    DEC LR12 1 ;;
    BNE LR12 CR0 chunk_{{ tag }} ;;
{% endif %}
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ rq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR13 ;;
{% endmacro %}

{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 {{ cr.rows }} ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ;;
{# One tile body is reused for every full channel block. #}
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ tiles }} ;;
{% if tiles > 1 %}
full_tile:
    {{ gemm('full', full) }}
    INC LR13 1 ; DEC LR14 1 ;;
    BLT.S CR1 LR14 full_tile ;;
{% endif %}
    {{ gemm('tail', tail) }}
    SET LR8 LR2 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 {{ tiles }} ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
{% for i in range(tiles) %}
    MULT.RC.VS LR0 0 LR0 {{ tail if loop.last else full }} {{ q }} ; AGG.SUM LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.q }}.H {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.q }}.H {{ q }} {{ cr.tmp }} LR9 ;;
    SET LR5 CR0 ;;
{% for i in range(tiles) %}
{% set ds = tail if loop.last else full %}
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR5 ; LD.MULT.CYCLIC LR5 {{ cr.gamma }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR5 1 ;;
    INC LR10 1 ;;
{% endfor %}
    DEC LR11 1 ; BNE LR11 CR1 row ;;
    HALT ;;
