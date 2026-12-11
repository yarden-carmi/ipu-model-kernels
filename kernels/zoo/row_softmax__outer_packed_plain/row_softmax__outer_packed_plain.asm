{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ ('.H' if n <= 128 else '.L') %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set stride = cr.geometry ~ '.L' %}
{% set paired = in0_d2 <= 64 %}
{% set chunks = (n + 127) // 128 %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro imm(r, v) %}
    SET {{ r }} CR0 ;;
{% if v >= 256 %}
    INC {{ r }} {{ v // 256 }} ;;
{% for j in range(8) %}
    ADD {{ r }} {{ r }} {{ r }} ;;
{% endfor %}
{% endif %}
{% if v % 256 %}
    INC {{ r }} {{ v % 256 }} ;;
{% endif %}
{% endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
{% macro rewind() %}
    SUB LR2 LR14 {{ stride }}{% if not paired %} ; SUB LR8 LR9 {{ stride }}{% endif %} ;;
{% endmacro %}
{% macro load_pair() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ stride }} ;;
{% endmacro %}
{% macro load_second() %}
{% if not paired %}
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ stride }} ;;
{% endif %}
{% endmacro %}
{% macro max_lane(lane, first=false, last=false, extra='') %}
    MULT.EE {{ lane }} CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ one }}{% if last %} ; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.tmp }} LR0{% endif %} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ;;
    SET LR12 CR0 ; SET LR11 CR0 ; SUB LR15 LR0 CR1 ;;
row:
{% if paired %}
    SET LR10 LR11 ;;
    INC LR10 {{ in0_d2 }} ;;
{% else %}
    SET LR10 LR11 ; SET LR9 LR14 ;;
{% if in0_d2 % 128 %}
    INC LR10 {{ in0_d2 % 128 }} ;;
    INC.MODP2 LR10 CR0 7 ; BGE.S LR10 LR11 second_block ;;
    INC LR9 1 ;;
second_block:
{% endif %}
{% if in0_d2 // 128 %}
    INC LR9 {{ in0_d2 // 128 }} ;;
{% endif %}
{% endif %}
{{ rewind() }}
{{ load_pair() }}
{{ max_lane('LR11', true, n == 1) }}
{% if n > 1 %}
{{ load_second() }}
{{ max_lane('LR10', last=n == 2) }}
{% endif %}
{% if n > 3 %}
{{ imm('LR4', (n // 2) - 1) }}
max_pairs:
{{ load_pair() }}
{{ max_lane('LR11') }}
{{ load_second() }}
{{ max_lane('LR10', extra='; DEC LR4 1 ; BLT.S CR1 LR4 max_pairs') }}
{% endif %}
{% if n > 1 and n % 2 %}
{{ load_pair() }}
{{ max_lane('LR11', last=true) }}
{% elif n > 2 %}
    ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% endif %}

{# Scatter scaled logits directly into R_ACC. Only exponentials (not a
   transposed input) are written to the per-row workspace. #}
{{ lut(cr.lut_exp2) }}
{{ rewind() }}
    SET LR3 CR0 ; SET LR7 CR0 ;;
{% if paired %}
    SET LR6 {{ cr.geometry }}.H ;;
    ADDB LRD6 LR11 ;;
{% endif %}
{% macro scatter(next=false, step=false, repeat='') %}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD6 LRD4 0{% if next %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ stride }}{% endif %}{% if step %} ; ADDBI LRD4 2{% endif %}{% if repeat %} ; DEC LR1 1 ; BLT.S CR1 LR1 {{ repeat }}{% endif %} ;;
{% endmacro %}
{% macro exp_chunk(count, ds, tag) %}
{% if paired %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 128 ;;
    INC LR4 128 ;;
{% else %}
    SET LR4 CR0 ;;
{% endif %}
{% if paired and count >= 2 %}
{{ load_pair() }}
{{ scatter(next=count >= 4) }}
{% if count >= 6 %}
{{ imm('LR1', count // 2 - 2) }}
gather_{{ tag }}:
{{ scatter(true, true, 'gather_' ~ tag) }}
{% endif %}
{% if count >= 4 %}
{{ scatter(step=true) }}
{% endif %}
{% elif count >= 2 %}
{{ imm('LR1', count // 2) }}
gather_{{ tag }}:
{{ load_pair() }}
    MULT.EE LR11 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR4 {{ one }} ;;
{{ load_second() }}
    INC LR4 1 ;;
    MULT.EE LR10 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR4 {{ one }} ;;
    INC LR4 1 ; DEC LR1 1 ; BLT.S CR1 LR1 gather_{{ tag }} ;;
{% endif %}
{% if count % 2 %}
{{ load_pair() }}
{% if paired and count >= 2 %}
{{ scatter(step=true) }}
{% elif paired %}
    MULT.EE LR11 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ;;
{% else %}
    MULT.EE LR11 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR4 {{ one }} ;;
{% endif %}
{% endif %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
    INC LR1 128 ;;
    MULT.EE LR1 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ;;
{% endmacro %}
{% if chunks > 1 %}
{{ imm('LR9', chunks - 2) }}
exp_full:
{{ exp_chunk(128, full, 'full') }}
    INC LR3 1 ; BLT.S LR3 LR9 exp_full ;;
{% endif %}
{{ exp_chunk((n - 1) % 128 + 1, tail, 'tail') }}

{# Square the roots and reduce across chunks before applying the reciprocal. #}
{{ lut(cr.lut_reciprocal) }}
    SUB LR3 LR0 CR1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
{% if chunks > 1 %}
{{ imm('LR5', chunks - 2) }}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
{% if chunks > 2 %}
sum_full:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR5 sum_full ;;
{% endif %}
{% endif %}
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM{% if chunks == 1 %}.FIRST{% endif %} LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ;;
{% macro normalize(ds, extra='') %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR15 ; INC LR15 1 {{ extra }} ;;
{% endmacro %}
{% if chunks > 1 %}
norm_full:
{{ normalize(full, '; INC LR3 1 ; BLT.S LR3 LR5 norm_full') }}
{% endif %}
{{ normalize(tail) }}
    INC LR12 1 ; INC.MODP2 LR11 CR1 7 ;;
{{ imm('LR6', in0_d2) }}
    BEQ LR12 LR6 next_plane ;;
{% if not paired %}
    BNE LR11 CR0 row ;;
    INC LR14 1 ;;
{% endif %}
    B row ;;
next_plane:
    DEC LR13 1 ;;
    BEQ LR13 CR0 end ;;
    ADD LR14 LR14 {{ cr.plane_step }} ; SET LR12 CR0 ; SET LR11 CR0 ; B row ;;
end:
    HALT ;;
