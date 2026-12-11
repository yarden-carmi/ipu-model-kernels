{# Each K-lane dot reduces into one lane of the current output tile. #}
{% macro digit(op, ds, next=true, bias=false) %}
    MULT.RC.{% if bias %}VE LR0 CR1{% else %}VV LR0 R0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ op }} LR1 {{ ds }}.L{% if next %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
{% macro chunk_digits() %}
    {{ digit('', cr.full) }} ;;
    {{ digit('', cr.full) }} ;;
{% endmacro %}
{% set chunks = (in0_d2 + 127) // 128 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR5 {{ cr.rows }} ;;
batch:
    SET LR12 CR0 ; SET LR15 {{ cr.lanes }} ;;
channel:
    SET LR4 LR13 ; SET LR14 {{ cr.tiles }} ;;
tile:
    SET LR1 CR0 ; SET LR10 {{ cr.last }} ;;
{% if in0_d1 % 128 %}
    BEQ LR14 CR1 row ;;
{% endif %}
    SET LR10 CR0 ;;
    INC LR10 127 ;;
    INC LR10 1 ;;
row:
    SET LR6 LR12 ; SET LR7 LR4 ; SET LR8 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ digit('.FIRST', cr.scalar, bias=true) }} ;;
    {{ digit('', cr.scalar, bias=true) }} ;;
    {{ digit('', cr.scalar, false, bias=true) }} ; INC LR6 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% if chunks <= 32 %}
{% for i in range(chunks) %}
    {{ chunk_digits() }}
{% if not loop.last %}
    {{ digit('', cr.full, false) }} ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% else %}
    {{ digit('', cr.full, false) }} ; INC LR6 1 ; INC LR1 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% endif %}
{% endfor %}
{% else %}
chunk:
    {{ chunk_digits() }}
    {{ digit('', cr.full, false) }} ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 end_dot ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; B chunk ;;
end_dot:
{% endif %}
{% if chunks > 32 %}
    INC LR1 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% endif %}
    BLT.S LR1 LR10 row ;;
{% if in0_d1 % 128 %}
    BEQ LR14 CR1 last_tile ;;
{% endif %}
    {{ store(cr.full) }}
    INC LR3 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 tile ;;
{% if in0_d1 % 128 %}
    B next_channel ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR3 1 ;;
next_channel:
{% endif %}
    SET LR12 LR6 ; DEC LR15 1 ;;
    BNE LR15 CR0 channel ;;
    SET LR13 LR4 ; DEC LR5 1 ;;
    BNE LR5 CR0 batch ;;
    HALT ;;
