{# binary_mul_scalar, const=1: out = in * 1.
   in0 and out0 share the packed layout lanes=2 (d2 along lanes), rows=[0,1,3],
   pack=4 on d3: one row group per (d0,d1,ceil(d3/4)), each group run = d2*4
   words padded to a multiple of 128 (cpg physical rows). Rows stay within one
   (d0,d1) plane. Each physical row is multiplied by the NX constant coeffc
   (1/F, F the input rows' scale factor for this row width) in one pipelined
   word per row (store current, prefetch next). Full groups loop at runtime
   (cpg chunks unrolled, ds(128) except the group's last chunk); the last
   group is an unrolled epilogue following the d3 tail masks. #}
{% set C = (in0_d2 * 4 + 127) // 128 %}
{% set G = in0_d0 * in0_d1 * ((in0_d3 + 3) // 4) %}
{% set tail_slots = ((in0_d3 - 1) % 4) + 1 %}
{% set tail_total = tail_slots * in0_d2 %}
{% set tail_chunks = (tail_total + 127) // 128 %}
{% macro word(ds, lastword=false, branch=false) %}
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if not lastword %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}
    ; INC LR1 1{% if not lastword %} ; INC LR2 1{% endif %}{% if branch %} ; BLT.S LR2 {{ cr.body_limit }} group{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR0 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR1 1 ;;
{% if G > 1 %}
group:
    {% for c in range(C) %}
    {{ word('CR15.L' if c < C - 1 else cr.ds_lastchunk ~ '.L', branch=(c == C - 1)) }}
    {% endfor %}
{% endif %}
    {% for c in range(C) %}
    {% if c < tail_chunks - 1 %}{% set eds = 'CR15.L' %}{% elif c == tail_chunks - 1 %}{% set eds = cr.ds_tail ~ '.L' %}{% else %}{% set eds = cr.ds_zero ~ '.L' %}{% endif %}
    {{ word(eds, lastword=(c == C - 1)) }}
    {% endfor %}
    HALT ;;
