{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro mac(first=false) -%}
MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro next_key() -%}
LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.kt }}
{%- endmacro %}
{% macro dot_store(ds) -%}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.dot }} LR0
{%- endmacro %}
{% macro block(i, tag, ds) %}
    {% if s0_k > 64 %}LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR10 LR11 ; SET LR12 LR11 ;;
    {% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR12 61 ;;
    {{ mac(i == 0) }} ; {{ next_key() }} ;;
reduce_{{ tag }}_{{ i }}:
    {{ mac() }} ; {{ next_key() }} ; INC LR10 1 ; BLT.S LR10 LR12 reduce_{{ tag }}_{{ i }} ;;
    {{ mac() }} ; INC LR10 1 ;
    {% if i+1 < s0_k//64 %}
    INC.MODP2 LR11 LR13 7 ;;
    BNE LR11 CR0 block_ready_{{ tag }}_{{ i }} ;;
    INC LR8 1 ;;
block_ready_{{ tag }}_{{ i }}:
    {% else %} {% if ds %}{{ dot_store(ds) }}{% endif %} ;;
    {% endif %}
{% endmacro %}
{% macro scaled_store(ds, save=true) %}
    {% if save %}{{ dot_store(ds) }} ;;{% endif %}
    LD.MULT R1 LR0 {{ cr.dot }} ; ADD LR10 LR13 LR13 ;;
    MULT.VE LR10 {{ cr.scale }} 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% macro reduce_tile(tag, ds=none) %}
    {% if s0_k == 64 %}
    SET LR10 LR2 ; SET LR12 LR2 ; ADD LR9 LR3 LR14 ;;
    {% else %}
    SET LR8 LR6 ; SET LR11 LR2 ; ADD LR9 LR3 LR14 ;;
    {% endif %}
    {% for i in range(s0_k//64) %}
    {{ block(i, tag, ds) }}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.s0_b }} ;;
    SET LR13 CR0 ; DEC LR4 1 ;;
    INC LR13 64 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
query:
    {% if s0_k == 64 %}LD.MULT R0 LR6 {{ cr.in0 }} ;;{% endif %}
    SET LR14 CR0 ;;
    {% set nt = (out0_d3+127)//128 %}
    {% if nt <= 16 and nt*(s0_k//64) <= 40 %}
    {% for t in range(nt) %}
    {% set ds = tail if loop.last else full %}
    {{ reduce_tile(t, ds) }}
    {{ scaled_store(ds, false) }}
    {% if not loop.last %}INC LR14 1 ;;{% endif %}
    {% endfor %}
    {% else %}
tile:
    {{ reduce_tile('loop') }}
    INC LR14 1 ;;
    BEQ LR14 {{ cr.tiles }} last_tile ;;
    {{ scaled_store(full) }}
    B tile ;;
last_tile:
    {{ scaled_store(tail) }}
    {% endif %}
    INC LR7 1 ; ADD LR6 LR6 {{ cr.arows }} ;;
    {% if s0_m > 1 %}
    BLT.S LR7 LR15 query ;;
    {% endif %}
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR3 LR3 {{ cr.rhs_head }} ;;
    {% if s0_k >= 128 %}
    INC LR1 {{ s0_k//128 }} ;;
    {% endif %}
    {% if s0_k % 128 %}
    INC.MODP2 LR2 LR13 7 ;;
    BNE LR2 CR0 head ;;
    INC LR1 1 ;;
    {% endif %}
    B head ;;
done:
    HALT ;;
