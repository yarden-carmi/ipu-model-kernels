{# Stage one head of packed keys at a time, aligning each fragment to the
   corresponding query row. Accumulate dot fragments directly into output lanes. #}
{% set full = cr.dsfull ~ '.L' %}
{% set tail = cr.dsfull ~ '.H' %}
{% set dotds = cr.query_ds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qk = cr.qf_in1 ~ '.L' %}
{% set one = k <= 128 and 128 % k == 0 %}
{% set aligned = one and k % 8 == 0 and in1_d2 % 128 == 0 %}
{% set flat = (m > 128 or n > 128) and k == 64 and in0_d2 % 128 == 0 and in1_d2 % 128 == 0 %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
    {% if value >= 2**(shift+7) %}{% for i in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}{% endif %}
    {% if (value // 2**shift) % 128 %} INC {{ reg }} {{ (value // 2**shift) % 128 }} ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro dot(first=true) -%}
{% if flat %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.query_ds }}.H {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.query_ds }}.H ;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ dotds }} {{ qi }} ; AGG.SUM{{ '.FIRST' if first else '' }} LR10 {{ dotds }} ;
{% endif %}
{%- endmacro %}
{% macro save(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    SUB LR5 LR0 CR1 ;;
head:
    SET LR7 LR3 ; SET LR8 LR4 ; SUB LR9 LR0 CR1 ;;
    SET LR10 CR0 ;;
key:
{% if flat %}
    LD.MULT R0 LR7 {{ cr.in1 }} ; BEQ LR8 CR0 key_low ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qk }} ; ACC.STRIDE 64 off on_inv LR0 ; INC LR7 1 ; SET LR8 CR0 ; B key_save ;;
key_low:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qk }} ; ACC.STRIDE 64 off on LR0 ; INC LR8 64 ;;
key_save:
    ACTIVATE.QUANTIZE identity {{ cr.query_ds }}.H {{ qk }} {{ cr.keys }} LR9 ; INC LR9 1 ; INC LR10 1 ;;
    BNE LR10 {{ cr.n }} key ;;
    SET LR3 LR7 ; SET LR4 LR8 ; B queries ;;
{% elif aligned %}
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    SET LR13 {{ cr.key_step_or_lanes }} ;;
    ADDBI LRD12 4 ;;
    SET LR12 {{ cr.key_step_or_lanes }} ;;
    SET LR14 LR12 ; SET LR15 LR13 ;;
    ADDB LRD12 LR8 ; ADDB LRD14 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ dotds }} {{ qk }} ; ACC.ADD.FIRST ;;
    {% for i in range(k//8) %}
    MULT.VE LR0 CR1 0 LR0 {{ dotds }} {{ qk }} ; ACC.RESHAPE LRD12 LRD14 0{% if not loop.first %} ; ADDBI LRD12 8 ; ADDBI LRD14 8{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ dotds }} {{ qk }} {{ cr.keys }} LR9 ; INC LR9 1{% endif %} ;;
    {% endfor %}
    INC LR10 1 ;;
{% else %}
    SET LR11 LR7 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR8 ; ADDB LRD14 LR2 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    SET LR12 CR1 ; SET LR14 {{ cr.k }} ;;
{% for i in range(24) %}
    ADD LR12 LR12 LR12 ;;
{% endfor %}
fragment:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qk }} ; ACC.ADD.FIRST ;;
lane:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qk }} ; ACC.RESHAPE LRD12 LRD14 7 ; DEC LR14 1 ; BEQ LR14 CR1 close_key ;;
    ADD LR13 LR13 LR12 ; ADD LR15 LR15 LR12 ;;
    BLT.S LR13 CR0 source_wrap ;;
    BLT.S LR15 CR0 close_fragment ;;
    B lane ;;
source_wrap:
    INC LR11 1 ; SET LR13 CR0 ; LD.MULT R0 LR11 {{ cr.in1 }} ; BLT.S LR15 CR0 close_fragment ;;
    B lane ;;
close_fragment:
    ACTIVATE.QUANTIZE identity {{ dotds }} {{ qk }} {{ cr.keys }} LR9 ; INC LR9 1 ; SET LR15 CR0 ; B fragment ;;
close_key:
    ACTIVATE.QUANTIZE identity {{ dotds }} {{ qk }} {{ cr.keys }} LR9 ; INC LR9 1 ; INC LR10 1 ;;
{% endif %}
{% if not flat %}
    BEQ LR10 {{ cr.n }} queries ;;
    SET LR11 LR10 ;;
    INC.MODP2 LR11 CR0 4 ;;
    BEQ LR11 CR0 key_group ;;
    {% if in1_d2 % 128 %}
    ADD LR7 LR7 {{ cr.key_step_or_lanes }} ; ADD LR8 LR8 {{ cr.key_lanes }}.L ;;
    {% elif in1_d2 // 128 <= 128 %}
    INC LR7 {{ in1_d2 // 128 }} ;;
    {% else %}
    {{ imm('LR11', in1_d2 // 128) }}
    ADD LR7 LR7 LR11 ;;
    {% endif %}
    BLT.S LR8 {{ cr.key_lanes }}.H key ;;
    DEC LR8 128 ; INC LR7 1 ; B key ;;
key_group:
    {# Remove the residual from the preceding group by tracking the next
       group via the padded distance from its final token. #}
    SET LR8 LR4 ; ADD LR7 LR7 {{ cr.group_step }} ;;
    {% if in1_d2 % 128 %}
    SET LR11 LR4 ; INC LR11 {{ (15 * (in1_d2 % 128)) % 128 }} ;;
    BLT.S LR11 {{ cr.key_lanes }}.H key ;;
    DEC LR7 1 ;;
    {% endif %}
    B key ;;
{% endif %}
queries:
    SET LR7 LR1 ; SET LR8 CR0 ;;
    {{ imm('LR15', m) }}
query:
    SET LR11 CR0 ; SET LR12 {{ cr.n }} ;;
{% if n <= 64 %}
    SET LR14 LR8 ;;
    INC.MODP2 LR14 CR0 1 ;;
{% endif %}
{% if one %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% endif %}
tile:
    SET LR10 CR0 ; LD.MULT R0 LR11 {{ cr.keys }} ;;
    DEC LR10 1 ; SET LR9 CR0 ;;
    INC LR9 {{ 125 if one else 126 }} ;;
    {% if one %}
    ADD LR13 LR9 CR1 ;;
    INC LR13 2 ;;
    BGE.S LR12 LR13 reduce_bound ;;
    SET LR9 LR12 ;;
    DEC LR9 3 ;;
reduce_bound:
    {% if n <= 64 %}
    BEQ LR14 CR0 reduce_ready ;;
    ADD LR9 LR9 {{ cr.n }} ; ADD LR10 LR10 {{ cr.n }} ;;
reduce_ready:
    {% endif %}
    BEQ LR12 CR1 last ;;
reduce:
    {{ dot() }} INC LR11 1 ; INC LR10 1 ; DEC LR12 1 ; LD.MULT R0 LR11 {{ cr.keys }} ; BLT.S LR10 LR9 reduce ;;
last:
    {{ dot() }} INC LR11 1 ; INC LR10 1 ; DEC LR12 1 ; B store ;;
    {% else %}
    {% if n <= 64 %}
    BEQ LR14 CR0 column ;;
    ADD LR10 LR10 {{ cr.n }} ; INC LR9 64 ;;
    {% endif %}
column:
    SET LR13 LR7 ; ADD LR14 LR2 {{ cr.k }} ; INC LR10 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    DEC LR10 1 ;;
    {{ dot() }} INC LR10 1 ; INC LR11 1 ; BGE.S {{ cr.key_lanes }}.H LR14 column_done ;;
more:
    INC LR13 1 ; DEC LR14 128 ; LD.MULT R0 LR11 {{ cr.keys }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; DEC LR10 1 ;;
    {{ dot(false) }} INC LR10 1 ; INC LR11 1 ; BLT.S {{ cr.key_lanes }}.H LR14 more ;;
column_done:
    DEC LR12 1 ; BEQ LR12 CR1 store ;;
    BLT.S LR9 LR10 store ;;
    LD.MULT R0 LR11 {{ cr.keys }} ; B column ;;
    {% endif %}
store:
    BEQ LR12 CR0 end_query ;;
    {{ save(full) }} B tile ;;
end_query:
{% if n <= 64 %}
    SET LR13 LR8 ;;
    INC.MODP2 LR13 CR0 1 ;;
    BNE LR13 CR0 pair_store ;;
    ADD LR13 LR8 CR1 ;;
    BEQ LR13 LR15 single_store ;;
    B query_advance ;;
pair_store:
    {{ save(full) }} B query_advance ;;
single_store:
    {{ save(tail) }} ;;
query_advance:
{% endif %}
{% if flat %}
    {% if n <= 64 %}
    INC LR8 1 ; BEQ LR2 CR0 query_low ;;
    {% else %}
    {{ save(tail) }} INC LR8 1 ; BEQ LR2 CR0 query_low ;;
    {% endif %}
    SET LR2 CR0 ; INC LR7 1 ; B query_check ;;
query_low:
    INC LR2 64 ;;
query_check:
{% else %}
    {% if n <= 64 %}
    ADD LR7 LR7 {{ cr.query_ds }}.L ; INC LR8 1 ;;
    {% else %}
    {{ save(tail) }} ADD LR7 LR7 {{ cr.query_ds }}.L ; INC LR8 1 ;;
    {% endif %}
{% endif %}
    BLT.S LR8 LR15 query ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
{% if flat %}
    SET LR1 LR7 ; B head ;;
{% else %}
    ADD LR2 LR2 {{ cr.k }} ; ADD LR4 LR4 {{ cr.k }} ;;
a_head:
    BLT.S LR2 {{ cr.key_lanes }}.H b_head ;;
    DEC LR2 128 ; INC LR1 1 ; B a_head ;;
b_head:
    BLT.S LR4 {{ cr.key_lanes }}.H head ;;
    DEC LR4 128 ; INC LR3 1 ; B b_head ;;
{% endif %}
done:
    HALT ;;
