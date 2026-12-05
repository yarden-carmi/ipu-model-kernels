# Two queries share each RHS load. Their dot products write adjacent output
# slices in R_ACC, ready for a single packed store.
{% set pair = m % 2 == 0 and n <= 64 %}
{% set swizzle = in1_d0 > 1 %}
{% set pipeline = pair and not swizzle and n > 1 %}
{% set two_rows = in1_d0 * in1_d1 > 128 %}
{% set base = cr.panel if swizzle else cr.rhs %}
{% set stride = 'LR5' if swizzle else cr.rhs_stride %}
{% set outer = pipeline and in0_d0 == 1 and n == 64 and 32 < k <= 64 and in1_d1 == k %}
{% if outer %}
# Pack adjacent columns, then exchange one row-address bit with one lane
# bit per butterfly pass. The final pass emits contiguous channel vectors.
{% macro move(ra, width, col, row, dst) %}
    MULT.VE {{ ra }} CR1 0 LR15 {{ cr.full_ds }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE {{ width }} {{ col }} {{ row }} {{ dst }}
{%- endmacro %}
{% macro panel_store(ds, ptr) %}
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.{{ ds }} {{ cr.qf_in1 }}.L {{ cr.panel }} {{ ptr }}
{%- endmacro %}
{% macro pack(load_next) %}
    {{ move('LR15', 64, 'off', 'on', 'LR15') }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.rhs }} ;;
    {{ move('LR15', 64, 'off', 'on', 'LR3') }} ; INC LR7 1 ; INC LR8 1 ; {{ panel_store('L', 'LR8') }}{% if load_next %} ; LD.MULT R0 LR7 {{ cr.rhs }} ; BLT.S LR8 LR10 pack_columns{% endif %} ;;
{%- endmacro %}
{% macro butterfly(tag, src, dst) %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR7 {{ src }} ; {% if dst %}INC LR8 {{ dst - 1 }}{% else %}DEC LR8 1{% endif %} ; INC LR9 {{ dst + 15 }} ;;
    LD.MULT R0 LR7 {{ cr.panel }} ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.panel }} ;;
shuffle{{ tag }}:
    {{ move('LR15', 16, 'on', 'off', 'LR15') }} ;;
    {{ move('LR14', 16, 'on', 'off', 'LR3') }} ; INC LR8 1 ; {{ panel_store('L', 'LR8') }} ;;
    {{ move('LR15', 16, 'on_inv', 'off', 'LR15') }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.panel }} ;;
    {{ move('LR14', 16, 'on_inv', 'off', 'LR3') }} ; INC LR7 1 ; INC LR9 1 ; LD.MULT R1 LR7 {{ cr.panel }} ; {{ panel_store('L', 'LR9') }} ; BLT.S LR8 LR10 shuffle{{ tag }} ;;
{%- endmacro %}
{% macro tap(high, acc='ACC.ADD') %}
    MULT.RC.VE {{ 'LR12 LR2' if high else 'LR15 LR1' }} 0 LR15 {{ cr.full_ds }}.L {{ cr.qf_in1 }}.L ; {{ acc }}
{%- endmacro %}
{% macro pairs(tag, carry) %}
{{ tag }}_pair:
    SET LR7 CR0 ; SET LR1 CR0 ; SET LR2 LR14 ; LD.MULT.CYCLIC LR7 {{ cr.panel }} LR15 ;;
    {{ tap(false, 'ACC.ADD.FIRST') }} ; INC LR0 1 ; LD.MULT R1 LR0 {{ cr.in0 }} ;;
    {{ tap(true) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.panel }} LR15 ;;
{{ tag }}_key:
    {{ tap(false) }} ; INC LR1 1 ;;
    {{ tap(true) }} ; INC LR2 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.panel }} LR15 ; BLT.S LR7 LR10 {{ tag }}_key ;;
    {{ tap(false) }} ; INC LR1 1 {% if carry %}; DEC LR6 2{% endif %} ;;
    {{ tap(true) }} ; INC LR2 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    {%- if carry %} ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BNE LR6 CR0 {{ tag }}_pair{% endif %} ;;
{%- endmacro %}
    INC LR14 128 ; INC LR12 192 ; INC LR3 2 ;;
    DEC LR4 1 ; SET LR11 {{ cr.counts }}.H ; INC LR12 192 ;;
    MULT.VE LR15 CR0 0 LR15 {{ cr.full_ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR7 129 ; {{ panel_store('L', 'LR7') }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.panel }} LR12 ;;
    INC LR12 64 ; SET LR5 CR0 ;;
outer_head:
    SET LR7 LR5 ; SET LR8 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR5 {{ cr.rhs }} ;;
    DEC LR8 1 ; INC LR10 29 ;;
pack_columns:
    {{ pack(true) }}
    {{ pack(false) }}
    SET LR5 LR7 ; INC LR10 50 ;;
{% for stage in range(5) %}
    {{ butterfly(stage, 64*(stage % 2), 64*(1-stage % 2)) }}
    {% if stage < 4 %}{% if stage % 2 == 0 %}DEC{% else %}INC{% endif %} LR10 64 ;;{% endif %}
{% endfor %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR7 64 ; DEC LR8 1 ; INC LR9 31 ;;
    LD.MULT R0 LR7 {{ cr.panel }} ; SET LR10 {{ cr.unpack_limits }}.L ;;
unpack_both:
    {{ move('LR15', 16, 'on', 'off', 'LR15') }} ; INC LR8 1 ; {{ panel_store('H', 'LR8') }} ;;
    {{ move('LR15', 16, 'on_inv', 'off', 'LR15') }} ; INC LR9 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.panel }} ; {{ panel_store('H', 'LR9') }} ; BLT.S LR8 LR10 unpack_both ;;
{% if k < 64 %}
    SET LR10 {{ cr.unpack_limits }}.H ;;
unpack_even:
    {{ move('LR15', 16, 'on', 'off', 'LR15') }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.panel }} ; {{ panel_store('H', 'LR8') }} ; BLT.S LR8 LR10 unpack_even ;;
{% endif %}
    SET LR10 CR0 ; SET LR6 LR13 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR10 {{ k - 2 }} ; DEC LR6 2 ;;
{% if m > 2 %}
    {{ pairs('stream', true) }}
{% endif %}
    {{ pairs('last', false) }}
    INC LR0 1 ; DEC LR11 1 ; BNE LR11 CR1 outer_head ;;
    HALT ;;
{% else %}
{% macro parity(ra, p, dst) %}
    MULT.VE {{ ra }} CR1 0 LR15 {{ cr.key_ds }}.H {{ cr.qf_in1 }}.L ; ACC.STRIDE 16 {{ p }} off {{ dst }}
{%- endmacro %}
{% macro save(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.panel }} LR2
{%- endmacro %}
{% macro dot(ra, dst) %}
    MULT.RC.VV LR15 {{ ra }} 0 LR15 {{ cr.key_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ dst }} {{ cr.key_ds }}.L
{%- endmacro %}
{% macro output() %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1
{%- endmacro %}
{% macro col(prefetch) %}
    {{ dot('R0', 'LR8') }} ; INC LR8 1 {% if pair %};;
    {{ dot('R1', 'LR9') }} ; INC LR9 1{% endif %}{% if prefetch %} ; ADD LR7 LR7 {{ stride }} ; LD.MULT.CYCLIC LR7 {{ base }} LR15 ; BLT.S LR8 LR12 column{% endif %} ;;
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
{% if pipeline %}
    DEC LR14 1 ; DEC LR13 1 ;;
{% endif %}
batch:
    SET LR1 LR2 ; SET LR11 {{ cr.counts }}.H ;;
head:
{% if pipeline %}
    # Seed column zero once per head; subsequent pairs prefetch it in the store.
    SET LR6 LR13 ; LD.MULT.CYCLIC LR1 {{ base }} LR15 ;;
rows:
    SET LR7 LR1 ; SET LR8 LR14 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {{ dot('R0', 'LR8') }} ; INC LR8 1 ; SET LR9 {{ cr.counts }}.L ; INC LR0 1 ; LD.MULT R1 LR0 {{ cr.in0 }} ;;
    {{ dot('R1', 'LR9') }} ; ADD LR7 LR7 {{ stride }} ; LD.MULT.CYCLIC LR7 {{ base }} LR15 ;;
{% if n > 2 %}
column:
    {{ col(true) }}
{% endif %}
    {{ col(false) }}
    {{ output() }} ; DEC LR6 2 ; LD.MULT.CYCLIC LR1 {{ base }} LR15 ; BNE LR6 CR1 rows ;;
{% else %}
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
    {{ output() }} ; DEC LR6 1 ; BNE LR6 CR1 rows ;;
{% endif %}
    ADD LR1 LR7 {{ stride }} ; DEC LR11 1 ; BNE LR11 CR1 head ;;
{% if swizzle %}
    INC LR2 1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% else %}
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% endif %}
    HALT ;;
{% endif %}
