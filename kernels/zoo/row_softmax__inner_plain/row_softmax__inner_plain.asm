{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.H' %}
{% set expqf = cr.scratch_qf ~ '.H' %}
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
{% macro imm_big(reg,value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value // 128) %}
    INC {{ reg }} 128 ;;
{% endfor %}
{% if value % 128 %}
    INC {{ reg }} {{ value % 128 }} ;;
{% endif %}
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro addplane(sub=false) %}
    LD.MULT.CYCLIC LR8 {{ cr.plane }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.{{ 'SUB' if sub else 'ADD' }} ;;
{% endmacro %}
{% macro residual(ds) %}
    LD.MULT.CYCLIC LR3 {{ cr.plane }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.SUB ;;
    SET LR8 LR3 ;;
    ADD LR8 LR8 {{ cr.M }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.plane }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.plane }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.SUB ;;
    ADD LR8 LR8 {{ cr.M }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.plane }} LR8 ;;
{% endmacro %}
{% macro exp_residual(ds, ptr='LR6') %}
    ADD LR8 {{ ptr }} {{ K }} ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ cr.scratch_qf }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ expqf }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR8 ;;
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
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR1 count_{{ slot }} ;;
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
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
{% endfor %}
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',31) }}
tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR1 tiny ;;
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE exp2 {{ one }} {{ root }} {{ cr.tmp }} LR7 ;;
    INC LR7 1 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',6) }}
c64:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 c64 ;;
{{ imm('LR7',14) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.tmp }} LR7 ;;
{{ imm('LR13',128) }}
{% if false %}
    {# The input row stays in R0 across max and exponentiation. Batch eight
       exponent rows so both table switches are amortized. #}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR3 1 ; INC LR10 16 ;;
batch:
{{ lut(cr.lut_exp2) }}
{{ imm('LR5',8) }}
{{ imm('LR7',5) }}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
batch_exp:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ expqf }} {{ cr.tmp }} LR5 ;;
    INC LR5 1 ; BEQ LR1 {{ cr.M }} batch_sum_setup ;;
    BLT.S LR5 LR10 batch_exp ;;
batch_sum_setup:
{{ lut(cr.lut_reciprocal) }}
{{ imm('LR4',8) }}
{{ imm('LR7',7) }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
batch_sum:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ expqf }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ; INC LR3 1 ; INC LR4 1 ;;
    {# Load the next exponent row while storing this result. On exit the
       read lands in unused scratch (at most slot 16). #}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ cr.byte_hi }}.H {{ cr.plane }} LR3 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ; BLT.S LR4 LR5 batch_sum ;;
    BLT.S LR1 {{ cr.M }} batch ;;
{% elif n in [256, 512] and in0_d2 % 4 == 0 %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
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
{% for i in range(n // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ expqf }} {{ cr.tmp }} LR5 ;;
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
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(n // 128 - 1) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM LR0 {{ full }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0{% else %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ; DEC LR6 {{ n // 128 - 1 }}{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{% for i in range(n // 128) %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ expqf }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.byte_hi }}.H {{ cr.plane }} LR3 ;;
{{ residual(full) }}
    INC LR3 1 ; INC LR6 1 ;;
{% endfor %}
    BLT.S LR6 LR5 batch256_sum ;;
    BLT.S LR1 {{ cr.M }} batch256 ;;
{% else %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
row:
{% if n % 128 != 0 %}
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
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ expqf }} {{ cr.tmp }} LR6 ;;
{{ exp_residual(full) }}
    INC LR6 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 direct_exp ;;
{% elif n % 128 == 0 %}
{% if n == 256 or n == 512 %}
{% for i in range(n // 128) %}
    {% if not loop.first %}INC LR6 1 ;;{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ expqf }} {{ cr.tmp }} LR6 ;;
{{ exp_residual(full) }}
{% endfor %}
{% else %}
packed_exp:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ expqf }} {{ cr.tmp }} LR6 ;;
{{ exp_residual(full) }}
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
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ expqf }} {{ cr.tmp }} LR6 ;;
{% endmacro %}
exp_chunk:
    BEQ LR14 CR1 exp_tail ;;
{{ exponent(full) }}
    INC LR6 1 ; DEC LR14 1 ; B exp_chunk ;;
exp_tail:
{{ exponent(tail) }}
{% endif %}
{{ lut(cr.lut_reciprocal) }}
{{ imm('LR9',15) }}
{{ imm('LR12',14) }}
{{ imm_big('LR11',256) }}
    SET LR14 {{ K }} ; SET LR6 CR0 ;;
    INC LR6 16 ;;
wloop:
    ADD LR8 LR6 {{ K }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ expqf }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE reciprocal {{ full }} {{ root }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR8 ;;
    INC LR6 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 wloop ;;
    SET LR14 {{ K }} ; SET LR6 CR0 ;;
    INC LR6 16 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% if n == 512 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM LR0 {{ full }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0{% else %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
{% elif n == 256 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ expqf }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; BEQ LR14 CR1 sum_tail ;;
    DEC LR14 1 ;;
sum_full:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ expqf }} ; AGG.SUM LR0 {{ full }} ;;
    ADD LR8 LR6 {{ K }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; BLT.S CR1 LR14 sum_full ;;
sum_tail:
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ expqf }} ; AGG.SUM LR0 {{ tail }} ;;
    ADD LR8 LR6 {{ K }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ cr.byte_hi }}.H ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
{% endif %}
{{ imm('LR8',11) }}
    ACTIVATE.QUANTIZE reciprocal {{ one }} {{ cr.scratch_qf }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ one }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR8 ;;
{{ imm('LR9',9) }}
{{ imm('LR10',10) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ one }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR9 ;;
    SET LR6 CR0 ; SET LR14 {{ K }} ; SET LR7 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    INC LR7 7 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    INC LR6 16 ;;
{% macro normalize(ds, advance=false) %}
{{ imm('LR8',15) }}
    {% if advance %}INC LR3 1 ; INC LR6 1 ; {% endif %}LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ expqf }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR11 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ expqf }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.tmp }} LR10 ;;
    ADD LR8 LR6 {{ K }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VE LR13 LR0 0 LR0 {{ ds }} {{ cr.byte_hi }}.H ; ACC.ADD ;;
{{ imm('LR8',11) }}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ ds }} {{ cr.byte_hi }}.H ; ACC.ADD ;;
    MULT.RC.VE LR13 LR0 0 LR0 {{ ds }} {{ cr.byte_hi }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    LD.MULT R1 LR10 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ cr.byte_hi }}.H ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.byte_hi }}.H {{ cr.plane }} LR3 ;;
{{ residual(ds) }}
{% endmacro %}
{% if n == 512 %}
{{ normalize(full) }}
{% for i in range(3) %}
{{ normalize(full, true) }}
{% endfor %}
{% elif n == 256 %}
{{ normalize(full) }}
{{ normalize(tail, true) }}
{% elif chunks <= 12 %}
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
    BLT.S LR4 LR15 row ;;
{% endif %}
{% macro transposePass(tag, plane_mul, store_mul, store_cr, add_rest, res=false) %}
    {# Transpose plane rows [a,b,c,k] over e into rows [b,a,e,cc] over c. #}
{% set cchunks = (in0_d2 + 127) // 128 %}
{% set cw_last = in0_d2 - (cchunks - 1) * 128 %}
{% set ew_last = n - (chunks - 1) * 128 %}
{% set store_act = ('relu' if act_out0 | default('identity') == 'identity' else act_out0) if add_rest else 'identity' %}
{% set store_qf = qo if add_rest else (cr.byte_hi ~ '.H') %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
{% for i in range(store_mul) %}
    ADD LR1 LR1 {{ cr.M }} ;;
{% endfor %}
{% for i in range(plane_mul) %}
    ADD LR2 LR2 {{ cr.M }} ;;
{% endfor %}
    SET LR13 CR0 ;;
    INC LR13 128 ;;
{{tag}}_b:
    SET LR3 CR0 ;;
{{tag}}_a:
    SET LR5 CR0 ; SET LR10 CR0 ;;
{{tag}}_cc:
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR11 LR13 ;;
{{ imm_big('LR8', cchunks - 1) }}
    BEQ LR5 LR8 {{tag}}_ccw_last ;;
    B {{tag}}_ccw_done ;;
{{tag}}_ccw_last:
{{ imm_big('LR11', cw_last) }}
{{tag}}_ccw_done:
    SET LR6 CR0 ;;
{{tag}}_k:
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR12 LR13 ;;
{{ imm_big('LR8', chunks - 1) }}
    BEQ LR6 LR8 {{tag}}_ew_last ;;
    B {{tag}}_ew_done ;;
{{tag}}_ew_last:
{{ imm_big('LR12', ew_last) }}
{{tag}}_ew_done:
    SET LR7 CR0 ;;
{{tag}}_e:
    SET LR8 LR2 ;;
    ADD LR8 LR8 LR10 ;;
    ADD LR8 LR8 LR6 ;;
    SET LR9 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDB LRD12 LR7 ;;
{{tag}}_c:
    LD.MULT.CYCLIC LR8 {{ cr.plane }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.RESHAPE LRD12 LRD14 7 ; INC LR8 {{ chunks }} ; INC LR9 1 ;;
    ADDBI LRD14 1 ;;
    BLT.S LR9 LR11 {{tag}}_c ;;
{{tag}}_store:
{% if add_rest %}
    SET LR8 LR1 ;;
    ADD LR8 LR8 {{ cr.M }} ;;
    ADD LR8 LR8 {{ cr.M }} ;;
    ADD LR8 LR8 {{ cr.M }} ;;
{{ addplane() }}
    ADD LR8 LR8 {{ cr.M }} ;;
{{ addplane() }}
    ADD LR8 LR8 {{ cr.M }} ;;
{{ addplane() }}
    ADD LR8 LR8 {{ cr.M }} ;;
{{ addplane() }}
{% endif %}
{{ imm_big('LR8', cchunks - 1) }}
    BEQ LR5 LR8 {{tag}}_store_last ;;
    ACTIVATE.QUANTIZE {{ store_act }} {{ full }} {{ store_qf }} {{ store_cr }} LR1 ;;
    B {{tag}}_store_done ;;
{{tag}}_store_last:
    ACTIVATE.QUANTIZE {{ store_act }} {{ cr.byte_hi }}.L {{ store_qf }} {{ store_cr }} LR1 ;;
{{tag}}_store_done:
{% if res %}
    LD.MULT.CYCLIC LR1 {{ cr.plane }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.byte_hi }}.H ; ACC.SUB ;;
    SET LR8 LR1 ;;
{% for i in range(2) %}
    ADD LR8 LR8 {{ cr.M }} ;;
{% endfor %}
{{ imm_big('LR9', cchunks - 1) }}
    BEQ LR5 LR9 {{tag}}_res_last ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.byte_hi }}.H {{ cr.plane }} LR8 ;;
    B {{tag}}_res_done ;;
{{tag}}_res_last:
    ACTIVATE.QUANTIZE identity {{ cr.byte_hi }}.L {{ cr.byte_hi }}.H {{ cr.plane }} LR8 ;;
{{tag}}_res_done:
{% endif %}
    INC LR1 1 ; INC LR7 1 ;;
{{ imm_big('LR8', chunks - 1) }}
    BEQ LR6 LR8 {{tag}}_ew_last2 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    B {{tag}}_ew_done2 ;;
{{tag}}_ew_last2:
{{ imm_big('LR12', ew_last) }}
{{tag}}_ew_done2:
    BLT.S LR7 LR12 {{tag}}_e ;;
    INC LR6 1 ;;
{{ imm_big('LR8', chunks) }}
    BLT.S LR6 LR8 {{tag}}_k ;;
    INC LR5 1 ;;
{{ imm_big('LR8', chunks * 128) }}
    ADD LR10 LR10 LR8 ;;
{{ imm_big('LR8', cchunks) }}
    BLT.S LR5 LR8 {{tag}}_cc ;;
    INC LR3 1 ;;
{{ imm_big('LR8', in0_d1 * in0_d2 * chunks) }}
    ADD LR2 LR2 LR8 ;;
{{ imm_big('LR8', in0_d0) }}
    BLT.S LR3 LR8 {{tag}}_a ;;
{{ imm_big('LR8', (in0_d0 * in0_d1 - 1) * in0_d2 * chunks) }}
    SUB LR2 LR2 LR8 ;;
    INC LR4 1 ;;
{{ imm_big('LR8', in0_d1) }}
    BLT.S LR4 LR8 {{tag}}_b ;;
{% endmacro %}
{{ transposePass('t2', 1, 3, cr.plane, false, true) }}
{{ transposePass('t3', 2, 4, cr.plane, false, true) }}
{{ transposePass('fin', 0, 0, cr.out0, true) }}
    NOP ;;
    NOP ;;
    NOP ;;
    NOP ;;
    NOP ;;
    NOP ;;
    NOP ;;
    NOP ;;
    HALT ;;
