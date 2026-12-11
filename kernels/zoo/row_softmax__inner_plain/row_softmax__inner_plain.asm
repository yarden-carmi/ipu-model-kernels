{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set saved = cr.scratch_qf ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set K = cr.chunks_n ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set chunks = (n + 127) // 128 %}
{% set tw = n - (chunks - 1) * 128 %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg,value) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ value }} ;;
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro coefficient(power,count,slot) %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 power_{{ slot }} ;;
{{ imm('LR7',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    SET LR8 CR0 ;;
    INC LR8 9 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count // 2) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR1 count_{{ slot }} ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
{% endmacro %}
    SET LR0 CR0 ;;
{{ lut(cr.lut_exp2) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
{{ coefficient(5,23,5) }}
{{ coefficient(15,85,6) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ clear() }}
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endfor %}
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',31) }}
tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 tiny ;;
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE exp2 {{ one }} {{ root }} {{ cr.tmp }} LR7 ;;
    INC LR7 1 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
{{ imm('LR13',128) }}
{% if n == 128 %}
    {# Keep each input in R0 through max and exponentiation. The final
       product reads R1, leaving the load slot free to fetch the next input. #}
{% macro batch128(count,tag) %}
{{ lut(cr.lut_exp2) }}
{{ imm('LR5',7) }}
{{ imm('LR7',5) }}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ; INC LR1 1 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR5 {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    INC LR5 1 ;;
{{ lut(cr.lut_reciprocal) }}
{{ imm('LR4',8) }}
{{ imm('LR7',7) }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
batch_sum_{{ tag }}:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ; INC LR3 1 ; INC LR4 1 ;;
    {# Load the next exponent row while storing this result. On exit the
        read lands in allocated scratch (at most slot 24). #}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ saved }} {{ cr.tmp }} LR3 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ; BLT.S LR4 LR5 batch_sum_{{ tag }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR11 {{ cr.M }} ;;
    INC LR3 {{ 32 + 2 * chunks }} ;;
    DEC LR3 1 {% if rows % 16 %}; DEC LR11 {{ rows % 16 }}{% endif %} ;;
{% if rows >= 16 %}
batch128_full:
{{ batch128(16,'full') }}
    BLT.S LR1 LR11 batch128_full ;;
{% endif %}
{% if rows % 16 %}
{{ batch128(rows % 16,'tail') }}
{% endif %}
{% elif n in [256, 512] and (in0_d2 % 4 == 0 or in0_d2 == 1) %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 {{ 32 + 2 * chunks }} ;;
batch256:
{{ lut(cr.lut_exp2) }}
    SET LR5 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    INC LR5 16 ; INC LR10 32 ; INC LR7 5 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
batch256_exp:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} {% if n == 512 %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }}{% else %}; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0{% endif %} ;;
{% if n == 512 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% endif %}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(n // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR5 {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
    INC LR5 1 ;;
{% endfor %}
    BEQ LR1 {{ cr.M }} batch256_sum_setup ;;
    BLT.S LR5 LR10 batch256_exp ;;
batch256_sum_setup:
{{ lut(cr.lut_reciprocal) }}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 16 ; INC LR7 7 ;;
batch256_sum:
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(n // 128 - 1) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0{% else %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ; DEC LR6 {{ n // 128 - 1 }}{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{% for i in range(n // 128) %}
    {% if not loop.first %}INC LR3 1 ; INC LR6 1 ; {% endif %}LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ saved }} {{ cr.tmp }} LR3 ;;
{% endfor %}
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 LR5 batch256_sum ;;
    BLT.S LR1 {{ cr.M }} batch256 ;;
{% else %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    INC LR3 {{ 32 + 2 * chunks }} ;;
    SET LR4 CR0 ;;
row:
{% if n % 128 != 0 %}
{% if false %}
    SET LR8 LR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR8 1 ;;
{% for i in range(chunks - 1) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; INC LR8 1 ;;
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% else %}
    SET LR8 LR1 ; SET LR14 {{ K }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR14 1 ;;
    INC LR8 1 ;;
    BEQ LR14 CR0 direct_max_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; BEQ LR14 CR1 direct_max_last ;;
direct_max_loop:
    LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR14 1 ;;
    INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; BLT.S CR1 LR14 direct_max_loop ;;
direct_max_last:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; B direct_max_end ;;
direct_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
direct_max_end:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% endif %}
{% elif n % 128 == 0 %}
    {# Logical chunks coincide with physical rows. Reduce each full vector
       directly and stream it back from the input for the exponent pass. #}
    SET LR8 LR1 ; SET LR14 {{ K }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if n == 512 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} {% if not loop.last %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% elif n == 256 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR8 1 ; BEQ LR14 CR1 packed_max_done ;;
packed_max:
    LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR14 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; INC LR8 1 ; BLT.S CR1 LR14 packed_max ;;
packed_max_done:
{% endif %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{% else %}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 {{ cr.chunks_n }}.H ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR12 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    INC LR12 16 ;;
    MULT.EE LR9 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ; B max_step ;;
max_reload:
    INC LR8 1 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
max_dispatch:
    SET LR11 LR9 ; BLT.S LR10 LR12 max_lane ;;
    INC.MODP2 LR11 CR0 4 ;;
    BNE LR11 CR0 max_lane ;;
max_vector:
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.scratch_qf }}.H {{ q }} ; AGG.MAX LR0 {{ cr.scratch_qf }}.H ; BEQ LR10 LR12 max_done ;;
    INC LR9 16 ; DEC LR10 16 ;;
    BEQ LR9 LR13 max_reload ;;
    BLT.S LR10 LR12 max_lane ;;
    B max_vector ;;
max_lane:
    MULT.EE LR9 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ;;
max_step:
    BEQ LR10 CR1 max_done ; INC LR9 1 ; DEC LR10 1 ;;
max_check_boundary:
    BEQ LR9 LR13 max_reload ;;
    B max_dispatch ;;
max_done:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
    SET LR5 CR0 ; SET LR14 {{ K }} ; SET LR0 CR0 ;;
    INC LR5 16 ;;

{# Walk the packed head at its original stride. Only one logical row's
   chunks are live in scratch, and its exp pass replaces them in place. #}
gather:
{% macro gather_part(tag, second) %}
    SET LR12 CR0 ;;
    INC LR12 8 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} {{ 'LR0' if second else 'LR13' }} ;;
{% if second %}
    ADD LR12 LR1 CR1 ;;
    BLT.S LR12 {{ cr.M }} {{ tag }}_load ;;
    SET LR12 CR0 ;;
    INC LR12 8 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR13 ; B {{ tag }}_loaded ;;
{{ tag }}_load:
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR13 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{{ tag }}_loaded:
    SET LR7 LR2 ;;
    INC.MODP2 LR7 CR0 4 ;;
    BLT.S LR7 CR1 {{ tag }}_direct ; SUB LR6 LR2 LR7 ;;
    SET LR8 {{ cr.byte_lo }} ; SET LR9 {{ cr.byte_hi }} ;;
    SET LR10 {{ cr.byte_lo }} ; SET LR11 {{ cr.byte_hi }} ; ADDB LRD8 LR7 ;;
{% for i in range(14) %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 {% if not loop.first %}; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endfor %}
    INC LR6 112 ; SET LR8 {{ cr.byte_lo }} ; SET LR9 {{ cr.byte_hi }} ;;
    ADDB LRD8 LR7 ; ADDBI LRD10 8 ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 ; B {{ tag }}_store ;;
{{ tag }}_direct:
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{{ tag }}_store:
    {% if second %}ADD LR12 LR5 {{ K }} ;{% else %}SET LR12 LR5 ;{% endif %} BEQ LR14 CR1 {{ tag }}_tail ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR12 ; B {{ tag }}_done ;;
{{ tag }}_tail:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR12 ;;
{{ tag }}_done:
{% endmacro %}
{{ gather_part('low',false) }}
{{ gather_part('high',true) }}
    BEQ LR14 CR1 gather_tail ;;
    INC LR1 1 ; INC LR5 1 ; DEC LR14 1 ; B gather ;;
gather_tail:
    ADD LR2 LR2 {{ cr.tail }}.H ;;
    BLT.S LR2 LR13 aligned ;;
    DEC LR2 128 ; INC LR1 1 ;;
aligned:
{% endif %}
{{ lut(cr.lut_exp2) }}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR14 {{ K }} ;;
    INC LR6 16 ; INC LR7 5 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
{% if n % 128 != 0 %}
direct_exp:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR6 ;;
    INC LR6 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 direct_exp ;;
{% elif n % 128 == 0 %}
{% if n == 256 or n == 512 %}
{% for i in range(n // 128) %}
    {% if not loop.first %}INC LR6 1 ; {% endif %}LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR6 ;;
{% endfor %}
{% else %}
packed_exp:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR6 ;;
    BEQ LR14 CR1 packed_exp_done ; INC LR6 1 ; DEC LR14 1 ;;
    B packed_exp ;;
packed_exp_done:
{% endif %}
{% else %}
{% macro exponent(ds) %}
    LD.MULT R0 LR6 {{ cr.tmp }} ; ADD LR12 LR6 {{ K }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.tmp }} LR6 ;;
{% endmacro %}
exp_chunk:
    BEQ LR14 CR1 exp_tail ;;
{{ exponent(full) }}
    INC LR6 1 ; DEC LR14 1 ; B exp_chunk ;;
exp_tail:
{{ exponent(tail) }}
{% endif %}
{{ lut(cr.lut_reciprocal) }}
    SET LR14 {{ K }} ; SET LR6 CR0 ;;
    INC LR6 16 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% if n == 512 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0{% else %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
{% elif n == 256 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; BEQ LR14 CR1 sum_tail ;;
    DEC LR14 1 ;;
sum_full:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; BLT.S CR1 LR14 sum_full ;;
sum_tail:
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
{% endif %}
    SET LR6 CR0 ; SET LR14 {{ K }} ; SET LR7 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    INC LR7 7 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    INC LR6 16 ;;
{% macro normalize(ds, advance=false) %}
    {% if advance %}INC LR3 1 ; INC LR6 1 ; {% endif %}LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ saved }} {{ cr.tmp }} LR3 ;;
{% endmacro %}
{% if n == 512 %}
{{ normalize(full) }}
{% for i in range(3) %}
{{ normalize(full, true) }}
{% endfor %}
{% elif n == 256 %}
{{ normalize(full) }}
{{ normalize(tail, true) }}
{% elif chunks <= 32 %}
{% for i in range(chunks) %}
{{ normalize(tail if loop.last else full, not loop.first) }}
{% endfor %}
{% else %}
norm_chunk:
    BEQ LR14 CR1 norm_tail ;;
{{ normalize(full) }}
    INC LR3 1 ; INC LR6 1 ; DEC LR14 1 ; B norm_chunk ;;
norm_tail:
{{ normalize(tail) }}
{% endif %}
    INC LR3 1 ; INC LR4 1 ;;
    NOP ;;
    BLT.S LR4 LR15 row ;;
{% endif %}
    SET LR10 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR10 {{ 32 + 2 * chunks }} ;;
{% if n == 512 and out0_d2 == 1 %}
    SET LR7 CR0 ;;
    INC LR7 7 ;;
output_row_fast:
{% for i in range(4) %}
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ saved }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR10 1 ;;
    INC LR3 1 ;;
{% endfor %}
    INC LR1 1 ;;
    BLT.S LR1 LR15 output_row_fast ;;
    HALT ;;
{% else %}
output_row:
    SET LR14 {{ K }} ;;
output_chunk:
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ saved }} ; ACC.ADD.FIRST ; BEQ LR14 CR1 output_tail ;;
{% if out0_d2 == 1 %}
    SET LR7 CR0 ;;
    INC LR7 7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR10 1 ; INC LR3 1 ; DEC LR14 1 ; B output_chunk ;;
output_tail:
{% if out0_d2 == 1 %}
    SET LR7 CR0 ;;
    INC LR7 7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR10 1 ; INC LR3 1 ; INC LR1 1 ;;
    BLT.S LR1 LR15 output_row ;;
    HALT ;;
{% endif %}
{% if false %}
    INC LR10 {{ 32 + 2 * chunks }} ; SET LR12 LR13 ; SET LR0 CR0 ;;
    DEC LR12 1 ;;
transpose_plane:
    SET LR4 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
transpose_column:
    ADD LR6 LR10 LR2 ; SET LR7 CR0 ;;
transpose_group:
    SET LR9 CR0 ; SET LR14 {{ cr.byte_hi }}.L ;;
    DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; DEC LR9 1 ;;
transpose_row:
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ one }} {{ saved }} ; AGG.SUM.FIRST LR9 {{ one }} ; INC LR9 1 ; INC LR7 1 ; ADD LR6 LR6 {{ K }} ; BEQ LR7 LR14 transpose_last ;;
    BLT.S LR9 LR12 transpose_row ;;
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B transpose_group ;;
transpose_last:
{% if out0_d2 == 1 %}
    SET LR14 CR0 ;;
    INC LR14 7 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.byte_hi }}.H {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR4 1 ; INC LR8 1 ;;
    BLT.S LR8 LR13 transpose_col_check ;;
    SET LR8 CR0 ; INC LR2 1 ;;
transpose_col_check:
    BLT.S LR4 {{ cr.chunks_n }}.H transpose_column ;;
    INC LR1 1 ; ADD LR10 LR10 {{ cr.byte_lo }} ;;
    SET LR14 CR0 ;;
    INC LR14 {{ out0_d0 * out0_d1 }} ;;
    BLT.S LR1 LR14 transpose_plane ;;
    HALT ;;
{% endif %}
