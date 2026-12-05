# Two queries share each RHS load. Their dot products write adjacent output
# slices in R_ACC, ready for a single packed store.
{% set pair = m % 2 == 0 and n <= 64 %}
{% set swizzle = in1_d0 > 1 %}
{% set two_rows = in1_d0 * in1_d1 > 128 %}
{% set base = cr.panel if swizzle else cr.rhs %}
{% set stride = 'LR5' if swizzle else cr.rhs_stride %}
{% macro parity(ra, p, dst) %}
    MULT.VE {{ ra }} CR1 0 LR15 {{ cr.key_ds }}.H {{ cr.qf_in1 }}.L ; ACC.STRIDE 16 {{ p }} off {{ dst }}
{%- endmacro %}
{% macro save(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.panel }} LR2
{%- endmacro %}
{% macro col(prefetch) %}
    MULT.RC.VV LR3 R0 0 LR15 {{ cr.key_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.key_ds }}.L ; INC LR8 1 {% if pair %};;
    MULT.RC.VV LR3 R1 0 LR15 {{ cr.key_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.key_ds }}.L ; INC LR9 1{% endif %}{% if prefetch %} ; ADD LR7 LR7 {{ stride }} ; LD.MULT.CYCLIC LR7 {{ base }} LR15 ; BLT.S LR8 LR12 column{% endif %} ;;
{% endmacro %}
{% if swizzle %}
    DEC LR7 1 {% if two_rows %}; INC LR6 2 ; INC LR8 128{% endif %} ;;
gather:
    LD.MULT R0 LR7 {{ cr.rhs }} ; INC LR7 1 ;;
{% if two_rows %}
    LD.MULT R1 LR7 {{ cr.rhs }} ; INC LR7 1 ;;
{% endif %}
{% for p in ['on', 'on_inv'] %}
{% if in1_d0 == 2 %}
    {{ parity('LR15', p, 'LR15') }} ; INC LR2 1 ; {{ save(cr.out_ds ~ '.H') }} ;;
{% else %}
{% if two_rows %}
    {{ parity('LR15', p, 'LR15') }} ;;
    {{ parity('LR8', p, 'LR6') }} ; ACTIVATE.QUANTIZE identity {{ cr.key_ds }}.H {{ cr.qf_in1 }}.L {{ cr.panel }} LR15 ;;
{% else %}
    {{ parity('LR15', p, 'LR15') }} ; ACTIVATE.QUANTIZE identity {{ cr.out_ds }}.H {{ cr.qf_in1 }}.L {{ cr.panel }} LR15 ;;
{% endif %}
    LD.MULT.CYCLIC LR15 {{ cr.panel }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.key_ds }}.H {{ cr.qf_in1 }}.L ; ACC.STRIDE 16 on off LR15 {% if p == 'on' %}; INC LR2 1{% endif %} ; {{ save(cr.out_ds ~ '.H') }} ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.key_ds }}.H {{ cr.qf_in1 }}.L ; ACC.STRIDE 16 on_inv off LR15 ; INC LR2 2 ; {{ save(cr.out_ds ~ '.H') }} ;;
{% if p == 'on' %}
    DEC LR2 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    DEC LR5 1 ; BNE LR5 CR1 gather ;;
    SET LR2 CR0 ; INC LR5 {{ in1_d0 }} ;;
    INC LR2 1 ;;
{% endif %}
    SET LR10 {{ cr.in0_d0 }} ; SET LR12 {{ cr.counts }}.L ;;
    DEC LR0 1 ; DEC LR4 1 ; DEC LR12 {{ 2 if pair else 3 }} ;;
batch:
    SET LR1 LR2 ; SET LR11 {{ cr.counts }}.H ;;
head:
    SET LR6 LR13 ;;
rows:
    SET LR7 LR1 ; SET LR8 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR7 {{ base }} LR15 ;;
{% if pair %}
    SET LR9 {{ cr.counts }}.L ; INC LR0 1 ; LD.MULT R1 LR0 {{ cr.in0 }} ;;
    DEC LR9 1 ; DEC LR6 1 ;;
{% endif %}
{% if n > 1 %}
column:
    {{ col(true) }}
{% endif %}
    {{ col(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; DEC LR6 1 ; BNE LR6 CR1 rows ;;
    ADD LR1 LR7 {{ stride }} ; DEC LR11 1 ; BNE LR11 CR1 head ;;
{% if swizzle %}
    INC LR2 1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% else %}
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% endif %}
    HALT ;;
