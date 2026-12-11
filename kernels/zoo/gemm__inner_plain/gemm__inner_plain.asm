{# Each K-lane dot reduces into one lane of the current output tile. #}
{% macro digit(op, ds, next=true, bias=false, input='R0') %}
    MULT.RC.{% if bias %}VE LR0 CR1{% else %}VV LR0 {{ input }}{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ op }} LR1 {{ ds }}.L{% if next %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
{% macro chunk_digits() %}
    {{ digit('', cr.full) }} ;;
    {{ digit('', cr.full) }} ;;
{% endmacro %}
{% set chunks = (in0_d2 + 127) // 128 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.rows }} ; SET LR11 CR0 ;;
    INC LR11 1 ;;
row:
    SET LR6 CR0 ; SET LR9 {{ cr.tiles }} ;;
{% if chunks <= 32 %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endif %}
tile:
    SET LR1 CR0 ; SET LR10 {{ cr.lanes }} ;;
{% if n % 128 %}
    BNE LR9 LR11 channel ;;
    SET LR10 {{ cr.last }} ;;
{% endif %}
channel:
{% if chunks <= 32 %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; DEC LR1 1 ; DEC LR10 1 ;;
channel_first:
    {{ digit('.FIRST', cr.scalar, bias=true) }} ; INC LR1 1 ; SET LR7 LR4 ;;
    {{ digit('', cr.scalar, bias=true) }} ;;
    {{ digit('', cr.scalar, bias=true) }} ;;
{% for i in range(chunks) %}
{% set r = 'R0' if i == 0 else 'R1' %}
    {{ digit('', cr.full, input=r) }} ;;
    {{ digit('', cr.full, input=r) }} ;;
{% if not loop.last %}
    {{ digit('', cr.full, false, input=r) }} ; INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% else %}
    {{ digit('', cr.full, input=r) }} ; BLT.S LR1 LR10 channel_first ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR7 LR4 ; SET LR8 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    {{ digit('.FIRST', cr.scalar, bias=true) }} ;;
    {{ digit('', cr.scalar, bias=true) }} ;;
    {{ digit('', cr.scalar, false, bias=true) }} ; INC LR6 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
chunk:
    {{ chunk_digits() }}
    {{ digit('', cr.full, false) }} ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 end_dot ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; B chunk ;;
end_dot:
    INC LR1 1 ;;
    BLT.S LR1 LR10 channel ;;
{% endif %}
{% if n % 128 %}
    BEQ LR9 LR11 last_tile ;;
{% endif %}
    {{ store(cr.full) }}
    INC LR3 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 tile ;;
{% if n % 128 %}
    B next_row ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR3 1 ;;
next_row:
{% endif %}
    ADD LR4 LR4 {{ cr.pitch }} ; DEC LR5 1 ;;
    BNE LR5 CR0 row ;;
    HALT ;;
