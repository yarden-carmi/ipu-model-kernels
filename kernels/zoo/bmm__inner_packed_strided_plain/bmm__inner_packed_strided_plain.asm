{# Both views walk flattened head-major vectors. Keep the query in R0,
   and stream the key vectors through the cyclic register. #}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% macro advance(ptr, lane, tag, step=k) %}
    {% if step // 128 %} INC {{ ptr }} {{ step // 128 }} ;; {% endif %}
    {% if step % 128 %}
    INC {{ lane }} {{ step % 128 }} ;;
    BLT.S {{ lane }} LR15 {{ tag }} ;;
    SUB {{ lane }} {{ lane }} LR15 ; INC {{ ptr }} 1 ;;
{{ tag }}:
    {% endif %}
{% endmacro %}
{% set aligned_keys = k <= 128 and k % 16 == 0 and 128 % k == 0 and n % (128 // k) == 0 %}
{% macro key_group(final=false) %}
    {% for j in range(128 // k) %}
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.dot_config }}.L ; INC LR11 1 ;
    {% if loop.first %} SET LR10 CR0 ; {% else %} INC LR10 {{ k }} ; {% endif %}
    {% if loop.last and not final %}
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; BLT.S LR11 LR12 group ;
    {% endif %} ;;
    {% endfor %}
{% endmacro %}
{% if aligned_keys %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR4 1 ; INC LR15 128 ;;
head:
    SET LR8 CR0 ;;
row:
    BEQ LR2 CR0 aligned ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dot_config }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.query }} ; B prepare ;;
aligned:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
prepare:
    {% set g = 128 // k %}
    {% set tail = (n-1)%128+1 %}
    SET LR9 LR3 ; SET LR7 CR1 ;;
tile:
    SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; BEQ LR7 {{ cr.tile_config }}.L tail_setup ;;
    DEC LR11 1 ; INC LR12 {{ 128-g-2 }} ; B group ;;
tail_setup:
    DEC LR11 1 ; {% if tail > g %} {% if tail-g-2 >= 0 %} INC LR12 {{ tail-g-2 }} ; {% else %} DEC LR12 1 ; {% endif %} B group ; {% else %} B last_group ; {% endif %} ;;
group:
    {{ key_group() }}
last_group:
    {{ key_group(true) }}
    BEQ LR7 {{ cr.tile_config }}.L tail ;;
    {{ store('L') }}
    INC LR9 1 ; INC LR7 1 ;;
    B tile ;;
tail:
    {{ store('H') }}
    {{ advance('LR1', 'LR2', 'query_ready') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_row }} row ;;
    INC LR9 1 ; SET LR7 CR0 ; INC LR6 1 ;;
    SET LR3 LR9 ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; SET LR7 CR0 ; B head ;;
done:
    HALT ;;
{% else %}
{# For unaligned vectors, turn one head of keys into feature rows. #}
{% macro gather() %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR10 CR1 0 LR15 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR12 {{ cr.tile_config }}.H ;
{%- endmacro %}
{% macro partial(first=false) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR4 1 ;;
head:
    SET LR15 CR0 ; SET LR8 {{ cr.dot_config }} ; SET LR11 CR0 ;;
    INC LR15 128 ; DEC LR11 1 ;;
feature:
    SET LR9 LR3 ; SET LR10 LR7 ; SET LR0 CR1 ;;
gather_tile:
    SET LR12 CR0 ; BEQ LR0 {{ cr.tile_config }}.L gather_tail ;;
gather_full:
    {{ gather() }} ;;
    {{ advance('LR9', 'LR10', 'next_full_key') }}
    INC LR12 1 ;;
    BLT.S LR12 LR15 gather_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L {{ cr.query }} LR11 ; INC LR11 1 ; INC LR0 1 ; B gather_tile ;;
gather_tail:
    {{ gather() }} BEQ LR12 {{ cr.last_col }} feature_done ;;
    {{ advance('LR9', 'LR10', 'next_tail_key') }}
    INC LR12 1 ; B gather_tail ;;
feature_done:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in1 }}.L {{ cr.query }} LR11 ; INC LR11 1 ; DEC LR8 1 ; BEQ LR8 CR1 keys_done ;;
    {{ advance('LR3', 'LR7', 'feature_ready', 1) }}
    B feature ;;
keys_done:
    {{ advance('LR9', 'LR10', 'next_head_key', 1) }}
    SET LR3 LR9 ; SET LR7 LR10 ; SET LR8 CR0 ;;
    SET LR0 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR9 LR10 ; SET LR11 LR1 ; SET LR15 LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR12 {{ cr.dot_config }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.query }} LR0 ; BEQ LR12 CR1 single ;;
    {{ partial(true) }} ADD LR9 LR9 {{ cr.tile_config }}.L ; LD.MULT.CYCLIC LR9 {{ cr.query }} LR0 ; DEC LR12 1 ;;
    B advance_query ;;
single:
    {{ partial(true) }} B tile_done ;;
reduce:
    {{ partial() }} ADD LR9 LR9 {{ cr.tile_config }}.L ; LD.MULT.CYCLIC LR9 {{ cr.query }} LR0 ; DEC LR12 1 ;;
advance_query:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 query_loaded ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
query_loaded:
    BNE LR12 CR1 reduce ;;
    {{ partial() }} ;;
tile_done:
    INC LR10 1 ;;
    BEQ LR10 {{ cr.tile_config }}.L row_done ;;
    {{ store('L') }}
    B tile ;;
row_done:
    {{ store('H') }}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    {{ advance('LR1', 'LR2', 'query_ready') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_row }} row ;;
    INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; SET LR7 CR0 ; B head ;;
done:
    HALT ;;
{% endif %}
