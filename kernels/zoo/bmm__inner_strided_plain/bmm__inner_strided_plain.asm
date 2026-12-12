{# Retain the streaming outer product, but broadcast the RHS coefficient
   onto the query lanes. The head view splits the flattened query matrix,
   so gather its query vectors before the outer-product loop. #}
{% macro imm(reg, value) %}
{% if value >= 256 %}
    {{ imm(reg, value // 16) }}
{% for bit in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if value % 16 or (value > 0 and value < 256) %}
    INC {{ reg }} {{ value if value < 256 else value % 16 }} ;;
{% endif %}
{% endmacro %}

{% macro mac(first) -%}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR8 1 ;
{%- endmacro %}

{% macro segment(tag, start, count, first, next_rhs) %}
    SET LR8 CR0 ;;
{% if start %}
    INC LR8 {{ start }} ;;
{% endif %}
    DEC LR8 1 ;;
{% if count > 2 %}
    SET LR10 CR0 ;;
    INC LR10 {{ start + count - 3 }} ;;
{% endif %}
{% if count > 1 %}
    {{ mac(first) }} LD.MULT.CYCLIC LR7 {{ cr.queries }} LR0 ; ADD LR7 LR7 {{ cr.ostep }} ;;
{% if count > 2 %}
{{ tag }}_mac:
    {{ mac(false) }} LD.MULT.CYCLIC LR7 {{ cr.queries }} LR0 ; ADD LR7 LR7 {{ cr.ostep }} ; BLT.S LR8 LR10 {{ tag }}_mac ;;
{% endif %}
{% endif %}
    {{ mac(first and count == 1) }}
{% if next_rhs %}
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.queries }} LR0 ; ADD LR7 LR7 {{ cr.ostep }} ;;
{% else %}
    ;;
{% endif %}
{% endmacro %}

{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;
{%- endmacro %}

{% macro head(slot, next) %}
{% set offset = slot * in1_d3 %}
{% set start = offset % 128 %}
{% set first = [128-start,k] | min %}
{% set middle = (k-first-1)//128 if k > first else 0 %}
{% set tail = k-first-middle*128 %}
head{{ slot }}:
    SET LR4 CR0 ; SET LR14 LR2 ;;
    {{ imm('LR14', offset // 128) }}
tile{{ slot }}:
    SET LR5 LR14 ; SET LR11 {{ cr.n }} ; ADD LR13 LR6 LR4 ;;
col{{ slot }}:
    ADD LR7 LR1 LR4 ; SET LR9 LR5 ;;
    SUB LR7 LR7 {{ cr.ostep }} ; DEC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.queries }} LR0 ; ADD LR7 LR7 {{ cr.ostep }} ;;
    {{ segment('first' ~ slot, start, first, true, tail > 0) }}
{% if middle %}
    SET LR12 CR0 ;;
    {{ imm('LR12', middle) }}
middle{{ slot }}:
    {{ segment('mid' ~ slot, 0, 128, false, true) }}
    DEC LR12 1 ; BLT.S CR1 LR12 middle{{ slot }} ;;
{% endif %}
{% if tail %}
    {{ segment('tail' ~ slot, 0, tail, false, false) }}
{% endif %}
{% if m % 128 and m > 128 %}
    INC LR4 1 ;;
    BEQ LR4 {{ cr.ostep }} tail_store{{ slot }} ;;
    {{ store('L') }} B advanced{{ slot }} ;;
tail_store{{ slot }}:
    {{ store('H') }} ;;
advanced{{ slot }}:
    DEC LR4 1 ;;
{% else %}
    {{ store('H' if m % 128 else 'L') }} ;;
{% endif %}
    ADD LR13 LR13 {{ cr.ostep }} ; ADD LR5 LR5 {{ cr.bstride }} ; DEC LR11 1 ; BLT.S CR1 LR11 col{{ slot }} ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.ostep }} tile{{ slot }} ;;
    ADD LR1 LR1 {{ cr.ahead }} ; ADD LR6 LR6 {{ cr.ohead }} ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
{% if slot == 3 %}
    ADD LR2 LR2 LR15 ; B {{ next }} ;;
{% endif %}
{% endmacro %}

{% set fast = m <= 128 and k >= 16 and k <= 128 and 128 % k == 0 and in0_d2 % 128 == 0 and in1_d3 == k %}
{% if fast %}
{# Full-width dot products: align each query once, then share each packed
   RHS load across all query rows for that output column. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{ imm('LR4', b*m) }}
    INC LR5 {{ 128-k }} ;;
align_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
align_query:
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_in0 }}.L {{ cr.queries }} LR3 ;;
    INC LR3 1 ;;
    BEQ LR3 LR4 dots_start ;;
    INC LR2 {{ k }} ; BLT.S LR2 LR5 align_query ;;
    SET LR2 CR0 ; INC LR1 1 ; B align_row ;;

{% macro dot_head(slot) %}
{% set offset = slot*in1_d3 %}
dot_head{{slot}}:
    SET LR5 LR2 ; SET LR11 {{ cr.n }} ; SET LR12 CR0 ;;
    {{ imm('LR5', offset//128) }}
    {{ imm('LR12', offset%128) }}
dot_col{{slot}}:
    SET LR7 LR1 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.queries }} ; DEC LR8 1 ;;
{% if m > 1 %}
dot_loop{{slot}}:
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.H ;
    LD.MULT R0 LR7 {{ cr.queries }} ; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 LR10 dot_loop{{slot}} ;;
{% endif %}
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.H ; INC LR8 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; ADD LR5 LR5 {{ cr.bstride }} ; DEC LR11 1 ; BLT.S CR1 LR11 dot_col{{slot}} ;;
    INC LR1 {{ m }} ; DEC LR3 1 ; BEQ LR3 CR1 dots_done ;;
{% if slot == 3 %}
    ADD LR2 LR2 LR15 ; B dot_head0 ;;
{% endif %}
{% endmacro %}

dots_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.b }} ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
{% if m == 2 %}
    DEC LR10 1 ;;
{% else %}
    {{ imm('LR10', [0,m-3] | max) }}
{% endif %}
    {{ imm('LR15', (4*in1_d3+127)//128) }}
{% for slot in range(4) %}
    {{ dot_head(slot) }}
{% endfor %}
dots_done:
    HALT ;;
{% else %}
{% set pitch = (in0_d2+127)//128 %}
{# Advance (row base, column) in the flattened stored query tensor. #}
{% macro advance(row, col, step, tag) %}
    {{ imm(row, (step//in0_d2)*pitch) }}
{% if step % in0_d2 %}
    {{ imm(col, step % in0_d2) }}
    BLT.S {{ col }} LR14 {{ tag }} ;;
    SUB {{ col }} {{ col }} LR14 ;;
    {{ imm(row, pitch) }}
{{ tag }}:
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR6 CR0 ; SET LR14 CR0 ;;
    {{ imm('LR14', in0_d2) }}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
gather_head:
    SET LR4 CR0 ;;
    {{ imm('LR4', k) }}
gather_k:
    SET LR7 LR1 ; SET LR8 LR2 ; SET LR5 CR0 ;;
    {{ imm('LR5', m) }}
gather_tile:
    SET LR11 CR0 ;;
gather_lane:
    SET LR9 LR7 ; SET LR10 LR8 ;;
    BLT.S LR10 LR15 gather_load ;;
gather_address:
    DEC LR10 128 ; INC LR9 1 ;;
    BGE.S LR10 LR15 gather_address ;;
gather_load:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; DEC LR5 1 ; BEQ LR5 CR1 gather_last ;;
    {{ advance('LR7','LR8',k,'gather_next') }}
    INC LR11 1 ;;
    BLT.S LR11 LR15 gather_lane ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.queries }} LR6 ;;
    INC LR6 1 ; B gather_tile ;;
gather_last:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.queries }} LR6 ;;
    INC LR6 1 ;;
    DEC LR4 1 ; BEQ LR4 CR1 gather_head_done ;;
    {{ advance('LR1','LR2',1,'gather_next_k') }}
    B gather_k ;;
gather_head_done:
    SET LR1 LR7 ; SET LR2 LR8 ; DEC LR3 1 ; BEQ LR3 CR1 outer_start ;;
    {{ advance('LR1','LR2',1,'gather_next_head') }}
    B gather_head ;;
outer_start:
    SET LR15 CR0 ;;
    {{ imm('LR15', (4*in1_d3+127)//128) }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR6 CR0 ;;
{% for slot in range(4) %}
    {{ head(slot, 'head0') }}
{% endfor %}
done:
    HALT ;;
{% endif %}
