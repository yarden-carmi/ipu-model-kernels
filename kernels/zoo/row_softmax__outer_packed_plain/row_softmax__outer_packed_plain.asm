{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set nreg = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set step = cr.stride ~ '.L' %}
{% set packed_pair = in0_d2 <= 64 and n % 2 == 0 %}
{% macro lut(table) %}
    SET LR15 CR0 ;; 
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR15 ; INC LR15 1 ;;
{% endfor %}
{% endmacro %}
{% macro gather_pair(next_load) %}
    MULT.EE LR3 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ;;
    MULT.EE LR9 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ; INC LR8 1 ; {{ next_load }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR13 CR0 ;;
    ADD LR13 LR12 LR12 ; SET LR1 CR0 ;;
plane:
    SET LR3 CR0 ; SET LR4 {{ cr.edge }}.L ; SET LR5 CR0 ;;
    ADD LR2 LR1 {{ cr.edge }}.H ;;
row:
{% if packed_pair and in0_d2 == 1 and n > 4 %}
    {# Reduce the two contiguous lanes together, preserving the scalar scan endpoint. #}
{% set pair = cr.tail ~ '.H' %}
    SET LR8 LR1 ; SET LR9 LR4 ; SET LR10 {{ nreg }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR9 128 ; DEC LR10 4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ pair }} {{ q }} ; AGG.MAX.FIRST LR0 {{ pair }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% if n > 6 %}
    SET LR15 CR0 ;;
    INC LR15 2 ;;
max_contiguous_pair:
    MULT.VE LR0 CR1 0 LR0 {{ pair }} {{ q }} ; AGG.MAX LR0 {{ pair }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR10 2 ; BNE LR10 LR15 max_contiguous_pair ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ pair }} {{ q }} ; AGG.MAX LR0 {{ pair }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% elif packed_pair %}
    {# Both members of a pair are in R0. Peel the last pair to avoid
       a lookahead read beyond the plane. #}
    SET LR8 LR1 ; SET LR9 LR4 ; SET LR10 {{ nreg }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR9 128 ; DEC LR10 2 ; SET LR15 CR0 ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ;;
{% if n > 2 %}
    INC LR15 2 ; B max_pair_odd ;;
max_pair:
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ;;
max_pair_odd:
    MULT.EE LR9 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR10 2 ; BNE LR10 LR15 max_pair ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ;;
{% endif %}
    MULT.EE LR9 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% elif n % 2 == 0 %}
    {# Pipeline the two interleaved packed streams, peeling the final load. #}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 {{ nreg }} ;;
    SET LR15 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    INC LR15 2 ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ; LD.MULT R1 LR9 {{ cr.in0 }} ; ADD LR8 LR8 {{ step }} ; ADD LR9 LR9 {{ step }} ; DEC LR10 2 ;;
    BEQ LR10 CR0 max_pipeline_last ;;
max_pipeline:
    MULT.EE LR4 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; LD.MULT R1 LR9 {{ cr.in0 }} ; ADD LR8 LR8 {{ step }} ; ADD LR9 LR9 {{ step }} ; DEC LR10 2 ; BNE LR10 LR15 max_pipeline ;;
max_pipeline_last:
    MULT.EE LR4 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% else %}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 {{ nreg }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ; B max_even_done ;;
max_even:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ;;
max_even_done:
    DEC LR10 1 ;;
    BEQ LR10 CR0 max_ready ;;
    LD.MULT R1 LR9 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; ADD LR8 LR8 {{ step }} ; ADD LR9 LR9 {{ step }} ; DEC LR10 1 ;;
    BNE LR10 CR0 max_even ;;
max_ready:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% endif %}
{{ lut(cr.lut_exp2) }}
{% if packed_pair %}
    SET LR8 LR1 ; SET LR7 CR1 ;;
{% for i in range((n + 127) // 128) %}
{% set width = [128, n - i * 128] | min %}
    SET LR6 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR6 1 {% if width > 4 %}; INC LR10 {{ width - 4 }}{% endif %} ;;
{% if width > 2 %}
gather_pair_{{ i }}:
{{ gather_pair('LD.MULT R0 LR8 ' ~ cr.in0 ~ ' ; BLT.S LR6 LR10 gather_pair_' ~ i) }}
{% endif %}
{{ gather_pair('LD.MULT R0 LR0 ' ~ cr.tmp) }}
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail if loop.last else full }} {{ root }} {{ cr.tmp }} LR7 ;;
{% if not loop.last %}
    INC LR7 1 ;;
{% endif %}
{% endfor %}
{% elif n == 128 and not packed_pair %}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR7 CR1 ;;
    SET LR6 CR0 ; SET LR15 LR12 ;;
    DEC LR6 1 ; DEC LR15 4 ;;
gather_fast:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; LD.MULT R1 LR9 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.EE LR4 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; ADD LR8 LR8 {{ step }} ; ADD LR9 LR9 {{ step }} ; INC LR6 1 ; BLT.S LR6 LR15 gather_fast ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; LD.MULT R1 LR9 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.EE LR4 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.tmp }} LR7 ;;
{% else %}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 {{ nreg }} ;;
    SET LR7 CR1 ;;
    SET LR15 LR12 ;;
    DEC LR15 1 ;;
gather_chunk:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
gather_even:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% if n % 2 %}
    BEQ LR10 CR1 gather_single ;;
{% endif %}
    MULT.EE LR3 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; LD.MULT R1 LR9 {{ cr.in0 }} ; INC LR6 1 ; DEC LR10 2 ;;
    MULT.EE LR4 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; ADD LR8 LR8 {{ step }} ; ADD LR9 LR9 {{ step }} ; INC LR6 1 ; BEQ LR10 CR0 gather_done ;;
    BLT.S LR6 LR15 gather_even ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR7 ;;
    INC LR7 1 ; B gather_chunk ;;
{% if n % 2 %}
gather_single:
    MULT.EE LR3 {{ cr.log }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ;;
{% endif %}
gather_done:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.tmp }} LR7 ;;
{% endif %}
{{ lut(cr.lut_reciprocal) }}
    SET LR8 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    BEQ LR8 LR7 sum_tail ;;
sum_full:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; INC LR8 1 ;;
    BLT.S LR8 LR7 sum_full ;;
sum_tail:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR8 CR1 ;;
{% macro normalize(ds) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR8 1 ;;
{% endmacro %}
    BEQ LR8 LR7 norm_tail ;;
norm_full:
{{ normalize(full) }}
    BLT.S LR8 LR7 norm_full ;;
norm_tail:
{{ normalize(tail) }}
    INC LR5 1 ; INC LR3 1 ; INC LR4 1 ;;
    BEQ LR5 {{ cr.stride }}.H plane_done ;;
    BLT.S LR3 LR12 even_ok ;;
    SET LR3 CR0 ; INC LR1 1 ;;
even_ok:
    BLT.S LR4 LR13 row ;;
    SET LR4 LR12 ; INC LR2 1 ; B row ;;
plane_done:
    BEQ LR14 CR1 done ;;
    DEC LR14 1 ; ADD LR1 LR1 {{ cr.plane_stride }} ;;
{% if in0_d2 >= 128 %}
    DEC LR1 {{ (in0_d2 - 1) // 128 }} ;;
{% endif %}
    B plane ;;
done:
    HALT ;;
