{% set flat = in1_head_major | default(k > 256) %}
{% set rhs = cr.rhs if flat else cr.in1 %}
{# Reduce aligned K chunks directly into query lanes of the packed output.
   A row can contain segments of up to four channels. Within each segment,
   keep the RHS chunk resident and stream the consecutive query rows. #}
{% macro dot(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{% macro sweep(tag, half, first) %}
    SET LR7 LR4 ; SET LR9 LR11 ; LD.MULT R0 LR10 {{ rhs }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BEQ LR7 LR8 {{ tag }}_last ;;
{{ tag }}:
    {{ dot(half, first) }} INC LR7 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.asteps }} ; BLT.S LR7 LR8 {{ tag }} ;;
{{ tag }}_last:
    {{ dot(half, first) }} INC LR7 1 ; ADD LR9 LR9 {{ cr.asteps }} ; INC LR8 1 ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if value >= 2 ** (shift+7) %}
{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (value // (2 ** shift)) % 128 %}
    INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% if flat %}
{# The contiguous heads view advances by n stored elements per key.
   Reassemble its key vectors once, outside the query loop. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ;;
    {{ number('LR14', in1_d0) }}
    {{ number('LR10', in1_d2*((in1_d1+127)//128)) }}
    {{ number('LR9', n*((in1_d1+127)//128)) }}
    SUB LR11 LR9 {{ cr.bsteps }}.L ;;
rhs_batch:
    SET LR1 LR15 ; SET LR13 CR0 ;;
    {{ number('LR12', in0_d1) }}
rhs_head:
    SET LR3 {{ cr.bsteps }}.H ;;
rhs_column:
    SET LR8 LR1 ; SET LR6 LR13 ;;
    {{ number('LR4', k) }}
rhs_chunk:
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
rhs_key:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.last_ds }}.H {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR7 {{ cr.last_ds }}.H ; INC LR7 1 ; DEC LR4 1 ; ADD LR8 LR8 LR9 ;;
    BLT.S LR8 LR10 rhs_dispatch ;;
    SUB LR8 LR8 LR10 ; INC.MODP2 LR6 CR1 7 ;;
    ADD LR8 LR8 LR15 ; BNE LR6 CR0 rhs_dispatch ;;
    INC LR8 1 ;;
rhs_dispatch:
    BEQ LR4 CR0 rhs_last ;;
    BLT.S {{ cr.limits }}.L LR7 rhs_full ;;
    B rhs_key ;;
rhs_full:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.rhs }} LR5 ; INC LR5 1 ; B rhs_chunk ;;
rhs_last:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.rhs }} LR5 ; INC LR5 1 ; ADD LR1 LR1 {{ cr.bsteps }}.L ; DEC LR3 1 ; BNE LR3 CR1 rhs_column ;;
    SUB LR1 LR8 LR11 ; SET LR13 LR6 ; DEC LR12 1 ; BNE LR12 CR1 rhs_head ;;
    BEQ LR14 CR1 rhs_done ;;
    SUB LR8 LR10 LR15 ; SET LR15 LR10 ; DEC LR14 1 ;;
    ADD LR10 LR10 LR8 ; B rhs_batch ;;
rhs_done:
{% endif %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; DEC LR1 1 ;;
head:
    SET LR3 {{ cr.bsteps }}.H ;;
group:
    SET LR14 {{ cr.limits }}.H ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
channel:
    SET LR5 LR13 ; SET LR6 {{ cr.loop_sizes }}.H ;;
segment:
    ADD LR8 LR4 LR6 ;;
    DEC LR8 1 ;;
    BLT.S LR8 {{ cr.limits }}.L segment_ready ;;
    SET LR8 {{ cr.limits }}.L ;;
segment_ready:
    SET LR11 LR5 ; SET LR10 LR15 ; SET LR12 {{ cr.loop_sizes }}.L ;;
{% if k > 128 %}
    {{ sweep('first', 'L', true) }}
{% if k <= 32*128 %}
{% for i in range((k-1)//128-1) %}
    INC LR11 1 ; INC LR10 1 ;;
    {{ sweep('middle_' ~ i, 'L', false) }}
{% endfor %}
    INC LR11 1 ; INC LR10 1 ;;
{% else %}
    INC LR11 1 ; INC LR10 1 ; DEC LR12 2 ;;
    BEQ LR12 CR0 tail_chunk ;;
middle_chunk:
    {{ sweep('middle', 'L', false) }}
    INC LR11 1 ; INC LR10 1 ; DEC LR12 1 ; BNE LR12 CR1 middle_chunk ;;
tail_chunk:
{% endif %}
{% endif %}
    {{ sweep('tail', 'H', k <= 128) }}
    SUB LR11 LR10 LR15 ; SUB LR12 LR7 LR4 ;;
    SUB LR5 LR9 LR11 ; SUB LR6 LR6 LR12 ; SET LR4 LR7 ; BNE LR8 {{ cr.limits }}.L channel_done ;;
    {{ store(cr.store_ds ~ '.L') }}
    SET LR4 CR0 ;;
    DEC LR4 1 ; BNE LR6 CR0 segment ;;
channel_done:
    ADD LR15 LR15 {{ cr.bsteps }}.L ; DEC LR3 1 ; DEC LR14 1 ; BEQ LR3 CR1 head_end ;;
    BNE LR14 CR0 channel ;;
    BLT.S LR4 CR0 group ;;
    {{ store(cr.store_ds ~ '.H') }}
    B group ;;
head_end:
    BLT.S LR4 CR0 next_head ;;
    {{ store(cr.last_ds ~ '.L') }}
next_head:
    SET LR13 LR5 ; DEC LR2 1 ; BNE LR2 CR1 head ;;
    HALT ;;
