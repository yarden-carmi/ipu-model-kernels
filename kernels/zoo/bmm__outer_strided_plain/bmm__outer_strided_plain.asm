{# Broadcast a query feature across a contiguous tile of key tokens. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;
{%- endmacro %}
{% macro product(first) %}
    {{ load_b() }} ;;
    {{ mac(first) }} DEC LR12 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
{% endmacro %}
{# With 16-aligned heads, a block never crosses an A row. Consume B
   before replacing its cyclic slot; peel the last load to stay in bounds. #}
{% macro block(first, check) %}
    {{ load_b() }} ;;
    {% for i in range(16) %}
    {{ mac(first and i == 0) }} ADD LR9 LR9 {{ cr.tiles }} ; {% if i > 0 %}INC.MODP2 LR15 CR1 7 ; {% endif %}{% if i < 15 %}{{ load_b() }} {% endif %};;
    {% endfor %}
    INC.MODP2 LR15 CR1 7 ; DEC LR12 16 ; BNE LR15 CR0 {{ check }} ;;
    INC LR11 1 ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; BEQ {{ cr.k }} LR10 fast_head ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR15 LR2 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; BNE {{ cr.k_tail16 }} CR0 generic ;;
    {{ block(true, 'first_check') }}
first_check:
    BEQ LR12 CR0 store_tile ;;
more_blocks:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    {{ block(false, 'block_check') }}
block_check:
    BNE LR12 CR0 more_blocks ;;
    B store_tile ;;
generic:
    {{ product(true) }}
    B advance ;;
inner:
    {{ product(false) }}
advance:
    BEQ LR12 CR0 store_tile ; INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 inner ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    B inner ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; ADD LR4 LR4 {{ cr.out_stride }} ;;
    SUB LR4 LR4 {{ cr.tiles }} ;;
    INC LR4 1 ;;
    BLT.S LR8 {{ cr.n }} row ;;
{% macro next_head(target) %}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.out0_d1 }} output_batch_{{ target }} ;;
output_rewind_{{ target }}:
    SUB LR4 LR4 {{ cr.out_stride }} ; DEC LR8 1 ; BNE LR8 CR1 output_rewind_{{ target }} ;;
    ADD LR4 LR4 {{ cr.tiles }} ; B output_ready_{{ target }} ;;
output_batch_{{ target }}:
    DEC LR6 1 ;;
output_batch_loop_{{ target }}:
    BEQ LR6 CR0 output_batch_done_{{ target }} ;;
    SUB LR4 LR4 {{ cr.tiles }} ; DEC LR6 1 ; B output_batch_loop_{{ target }} ;;
output_batch_done_{{ target }}:
    SET LR6 {{ cr.out0_d1 }} ;;
output_ready_{{ target }}:
    SUB LR3 LR9 LR10 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR2 LR11 normalized_{{ target }} ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ;;
normalize_{{ target }}:
    BLT.S LR2 LR11 normalized_{{ target }} ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ;;
    B normalize_{{ target }} ;;
normalized_{{ target }}:
    BLT.S LR6 {{ cr.out0_d1 }} {{ target }} ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ;;
    B {{ target }} ;;
{% endmacro %}
    {{ next_head('head') }}
full:
    {{ store('L') }}
    INC LR4 1 ;;
    B tile ;;

{# A 64-feature head stays in one A row. Reuse that load across
   full output tiles, and keep the B stream one load ahead. #}
fast_head:
    B fast_regular ;;
fast_regular:
    SET LR7 LR1 ; SET LR8 CR0 ;;
fast_row:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR10 CR1 ;;
fast_tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.k }} ;;
    DEC LR9 1 ; DEC LR12 4 ; {{ load_b() }} ;;
    {{ mac(true) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ;;
fast_reduce:
    {{ mac(false) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ;;
    {{ mac(false) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 2 ; BGT.S LR12 CR1 fast_reduce ;;
    {{ mac(false) }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BLT.S LR10 {{ cr.tiles }} fast_more ;;
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; ADD LR4 LR4 {{ cr.out_stride }} ;;
    SUB LR4 LR4 {{ cr.tiles }} ;;
    INC LR4 1 ;;
    BLT.S LR8 {{ cr.n }} fast_row ;;
    {{ next_head('fast_head') }}
fast_more:
    {{ store('L') }}
    INC LR4 1 ; INC LR10 1 ; B fast_tile ;;

{# Two output tiles: retain their first B rows in separate cyclic slots.
   This lets the last MAC prefetch the next A row, and the following
   first MAC store the previous result without an intervening word. #}
paired_head:
    SET LR11 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    INC LR11 128 ; INC LR10 128 ; SET LR7 LR1 ;;
    INC LR10 128 ;;
    SET LR9 LR3 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR11 ; ADD LR7 LR7 {{ cr.arows }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR10 ; INC LR9 1 ; SET LR12 LR2 ;;
    SET LR9 LR3 ; INC LR12 60 ;;
    B paired_first ;;

{% macro middle(lastbranch='', extra='') %}
paired_loop_{{ caller() }}:
    {{ mac(false) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; BLT.S LR15 LR12 paired_loop_{{ caller() }} ;;
    {{ mac(false) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 {{ extra }} {{ lastbranch }} ;;
{% endmacro %}

paired_first:
    MULT.RC.VE LR11 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_b() }} INC LR9 2 ; SET LR15 LR2 ;;
    {% call middle('', ' ; INC LR8 1') %}a{% endcall %}
    {{ mac(false) }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR9 LR3 ; INC LR15 1 ; INC LR4 1 ;;
    MULT.RC.VE LR10 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_b() }} INC LR9 3 ; SET LR15 LR2 ;;
    {% call middle(' ; BEQ LR8 ' ~ cr.n ~ ' paired_last') %}b{% endcall %}
    {{ mac(false) }} LD.MULT R0 LR7 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR9 LR3 ; INC LR15 1 ; INC LR4 1 ;;
    MULT.RC.VE LR11 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_b() }} INC LR9 2 ; SET LR15 LR2 ; ADD LR7 LR7 {{ cr.arows }} ; B paired_loop_a ;;
paired_last:
    {{ mac(false) }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR15 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR6 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    INC LR3 128 ; ADD LR2 LR2 {{ cr.k }} ;;
paired_norm:
    BLT.S LR2 LR11 paired_norm_done ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B paired_norm ;;
paired_norm_done:
    BLT.S LR6 {{ cr.out0_d1 }} paired_head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B paired_head ;;

done:
    HALT ;;
