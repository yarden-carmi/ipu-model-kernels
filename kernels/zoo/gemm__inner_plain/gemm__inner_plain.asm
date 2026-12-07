{% set rem = (k-1)%128+1 %}
{% set nt = (n-1)%128+1 %}
{% set dot = 128 < k <= 256 and nt < 128 %}
{% macro step(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endmacro %}
{% macro steps(count) %}
{% for i in range(count//4) %}
    {{ step(0) }}{{ step(0) }}{{ step(0) }}{{ step(0) }}
{% endfor %}
{% for i in range(count%4) %}{{ step(0) }}{% endfor %}
{% endmacro %}
{% macro emit(count, word) %}
{% for i in range(count//4) %}
    {{ word() }}{{ word() }}{{ word() }}{{ word() }}
{% endfor %}
{% for i in range(count%4) %}{{ word() }}{% endfor %}
{% endmacro %}
{% macro mul(slot='LR0') %}
    MULT.RC.VE {{ slot }} LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1
{%- endmacro %}
{% macro loadw(slot='LR0') %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro store(ds) %}
    INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10
{%- endmacro %}
{% if k == 384 and n <= 384 and nt == 128 and in0_d0 == 1 %}
{# Keep each tile's bias resident while the three K rows stream. #}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
    SET LR13 CR0 ; INC LR15 128 ; SET LR10 CR0 ;;
    DEC LR13 1 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR2 LR15 ; SET LR4 CR0 ; DEC LR1 3 ;;
{% for j in range(n//128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR2{% if j > 0 %} ; ADD LR4 LR4 {{ cr.wstride }} ; ADD LR2 LR2 LR15{% endif %}{% if j == 0 %} ; DEC LR6 2 ; DEC LR14 1 ; SET LR9 {{ cr.positions }}{% else %}{% if j == 1 %} ; DEC LR10 1{% endif %}{% endif %} ;;
{% endfor %}
{% if n == 128 %}    DEC LR10 1 ;;{% endif %}
long_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 3 ; SET LR8 {{ cr.blocks }} ; SET LR2 LR15 ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ; INC LR6 3 ; INC LR14 3 ; SET LR4 LR0 ;;
long_tile:
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadw() }} ; SET LR3 LR13 ;;
    {{ steps(128) }}
    {{ steps(127) }}
    {{ mul() }} ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
    {{ loadw() }} ; SET LR3 LR13 ; DEC LR8 1 ;;
    {{ mul() }} ; {{ loadw() }} ; ADD LR2 LR2 LR15 ;;
    {{ steps(126) }}
    {{ mul() }} ; {{ store(cr.full) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ; BGE.S LR8 CR0 long_tile ;;
    DEC LR9 1 ; BNE LR9 CR0 long_row ;;
    HALT ;;
{% elif dot and n > 128 and rem >= 8 %}
{# Stream full tiles, then combine a 128-wide dot per tail lane with
   outer products over the short final K chunk. Pin the first bias. #}
    INC LR13 128 ; INC LR14 127 ; DEC LR15 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR13 ; DEC LR7 2 ; SET LR1 CR1 ; SET LR11 LR15 ;;
    SET LR5 LR13 ; SET LR8 {{ cr.blocks }} ; ADD LR12 LR13 LR13 ;;
fast_batch:
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR9 {{ cr.positions }} ; SUB LR10 LR11 {{ cr.gap }} ;;
fast_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR7 2 ; INC LR1 2 ; ADD LR10 LR10 {{ cr.gap }} ;;
fast_tile:
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadw() }} ; SET LR3 LR15 ; SET LR6 {{ cr.chunk_count }} ;;
    {{ mul() }} ; {{ loadw() }} ; SET LR5 LR0 ;;
    {{ mul() }} ; {{ loadw() }} ; DEC LR8 1 ;;
    {{ steps(128) }}
    {{ steps(rem-3) }}
    {{ mul() }} ; {{ loadw() }} ; {{ store(cr.full) }} ; BNE LR8 CR0 fast_tile ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR12 ; INC LR6 1 ; INC LR4 128 ; SET LR2 LR15 ;;
{% if nt > 1 %}
fast_dot:
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR12 ; INC LR6 1 ; BLT.S LR2 {{ cr.tail_last }} fast_dot ;;
{% endif %}
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; {{ loadw() }} ; SET LR3 LR14 ;;
    {{ steps(rem-8) }}
    {{ mul() }} ; {{ loadw() }} ; DEC LR9 1 ;;
    {{ mul() }} ; {{ loadw() }} ; SET LR5 LR13 ;;
    {{ mul() }} ; {{ loadw() }} ; SET LR8 {{ cr.blocks }} ; BLT.S LR9 CR0 fast_batch_end ;;
    {{ steps(4) }}
    {{ mul() }} ; {{ store(cr.tail) }} ; LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR4 LR0 ; B fast_row ;;
fast_batch_end:
    {{ steps(2) }}
    {{ mul() }} ; {{ loadw() }} ; ADD LR11 LR11 {{ cr.blocks }} ;;
    {{ mul() }} ; {{ loadw() }} ; INC LR11 1 ;;
    {{ mul() }} ; {{ store(cr.tail) }} ; SET LR4 LR0 ; BLT.S LR11 {{ cr.gap }} fast_batch ;;
    HALT ;;
{% elif k <= 256 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 {{ cr.gap }} ; SET LR13 CR0 ;;
    INC LR13 128 ; ADD LR12 LR12 {{ cr.blocks }} ; DEC LR11 1 ;;
    DEC LR1 1 ;;
batch:
    SET LR9 {{ cr.positions }} ; SET LR10 LR11 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR7 CR0 ;;
{% if k > 128 %}
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR8 {{ cr.blocks }} ;;
{% else %}
    SET LR8 {{ cr.blocks }} ;;
{% endif %}
{% if nt == 128 or n > 128 %}
tile:
    SUB LR4 LR7 CR1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ steps(k if k <= 128 else 128) }}
{% if k > 128 %}
    {{ steps(rem) }}
{% endif %}
    INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADD LR7 LR7 {{ cr.wstride }} ; DEC LR8 1 ; {% if nt == 128 %}BNE LR8 CR0{% else %}BLT.S CR1 LR8{% endif %} tile ;;
{% endif %}
{% if nt < 128 %}
    SUB LR4 LR7 CR1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
{% if dot %}
    ADD LR6 LR7 {{ cr.wstride }} ; SET LR2 LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR13 ; INC LR6 1 ; DEC LR2 1 ;;
{% if nt > 1 %}
dot_loop:
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR13 ; INC LR6 1 ; BLT.S LR2 {{ cr.tail_last }} dot_loop ;;
{% endif %}
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 128 ; SET LR3 LR13 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
    {{ steps(rem) }}
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ steps(k) }}
{% endif %}
    INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% endif %}
    ADD LR10 LR10 {{ cr.gap }} ; DEC LR9 1 ; BNE LR9 CR0 row ;;
    INC LR11 1 ;;
    ADD LR11 LR11 {{ cr.blocks }} ;;
    BLT.S LR11 LR12 batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 {{ cr.gap }} ;;
    ADD LR12 LR12 {{ cr.blocks }} ; DEC LR11 1 ;;
batch:
    SET LR10 LR11 ; SET LR9 {{ cr.positions }} ;;
row:
    SET LR8 {{ cr.blocks }} ; SET LR7 CR0 ;;
tile:
    SET LR4 LR7 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 {{ cr.chunk_count }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    SET LR6 LR1 ;;
chunk:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{ steps(128) }}
{% if rem != 128 %}
    DEC LR5 1 ; BEQ LR5 CR0 last_chunk ;;
{% else %}
    DEC LR5 1 ; BEQ LR5 CR0 finish ;;
{% endif %}
    INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; B chunk ;;
{% if rem != 128 %}
last_chunk:
    INC LR6 1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR3 1 ;;
    {{ steps(rem) }}
{% endif %}
finish:
    INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADD LR7 LR7 {{ cr.wstride }} ; DEC LR8 1 ; BNE LR8 CR0 tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR9 1 ; {% if in0_d0 == 1 %}BNE LR9 CR0 row{% else %}ADD LR10 LR10 {{ cr.gap }} ; BNE LR9 CR0 row{% endif %} ;;
{% if in0_d0 != 1 %}
    INC LR11 1 ;;
    ADD LR11 LR11 {{ cr.blocks }} ;;
    BLT.S LR11 LR12 batch ;;
{% endif %}
    HALT ;;
{% endif %}
