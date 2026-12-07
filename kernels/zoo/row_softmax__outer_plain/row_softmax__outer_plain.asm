{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set seed_q = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro imm(reg,val) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ val }} ;;
{% endmacro %}
{# Generate the dyadic coefficients without folded constants. #}
{% macro coefficient(power,count,slot) %}
{{ imm('LR1',7) }}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{% if power %}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed_q }} ; ACC.SUB ; DEC LR6 1 ;;
    BNE LR6 CR0 power_{{ slot }} ;;
{% endif %}
{{ imm('LR1',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ seed_q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed_q }} ; ACC.ADD ; DEC LR6 1 ;;
    BNE LR6 CR0 count_{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}
{{ lut(cr.lut_exp2) }}
    SET LR0 CR0 ;;
{{ imm('LR13',128) }}
    SET LR11 LR13 ;;
    INC LR11 128 ;;
{{ imm('LR1',7) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ seed_q }} {{ cr.tmp }} LR1 ;;
{% for p,c,s in [(5,23,5),(13,21,6),(19,18,8),(26,19,9),(16,1,10),(2,1,12),(10,1,13),(0,80,11)] %}
{{ coefficient(p,c,s) }}
{% endfor %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    SET LR8 {{ cr.KP }}.L ; SET LR2 CR0 ;;
    DEC LR8 1 ; SUB LR10 LR15 CR1 ;;
{# LR2 is the column's first row (column-major over (h, chunk), chunks
   innermost). LR9 is the end of the current batch (b) block. #}
    SET LR9 {{ cr.KP }}.H ;;

{# Combine staggered exp2 quantizations in a wide accumulator. Phase zero
   arrives prefetched. The final speculative preload lands on the already
   initialized first row of phase one, inside the roots buffer. #}
{% macro weights(ds,first=false,loop_tag=none,save=false) %}
{% for phase in range(2) %}
     MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root if loop.first else cr.tail ~ '.H' }} ; ACC.ADD{% if first and loop.first %}.FIRST{% endif %}{% if loop.last and save %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR6 {{ cr.roots }} LR0 ; ADD LR6 {{ 'LR5' if loop.first else 'LR6' }} LR15{% elif loop_tag %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 {{ loop_tag }}{% endif %}{% if loop.first %} ; INC LR5 1{% endif %} ;;
{% endfor %}
{% endmacro %}

{# Input and the first coefficient are prefetched by the preceding column.
   Peel the last column to avoid a read beyond the input tile. #}
{% macro exponent(ds,next_label='') %}
{% for slot in [5,6,8,9] %}
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ q }} ; ACC.{% if loop.last %}SUB{% else %}ADD{% endif %}{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ q }} ; ACC.{% if loop.last %}ADD{% else %}SUB{% endif %} ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ q }} ; ACC.{% if loop.last %}ADD{% else %}SUB{% endif %} ; LD.MULT {% if loop.last %}R0{% else %}R1{% endif %} LR7 {{ cr.tmp }} ; INC LR7 {{ 2 if slot == 6 else 1 }} ;;
{% endfor %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; SET LR6 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% for phase in range(1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ cr.tail }}.H {{ cr.roots }} LR6 ; ADD LR6 LR6 LR15 ; INC LR5 1{% if next_label %} ; LD.MULT R1 LR14 {{ cr.tmp }}{% endif %} ;;
{% if next_label %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.KP }}.H ; SET LR7 LR14 ; BLT.S LR5 LR10 {{ next_label }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{# One softmax per active lane; successive rows of a column are HK memory rows apart. #}
{% macro tile(tag,ds) %}
{{ lut(cr.lut_exp2) }}
{{ imm('LR1',11) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
    SET LR4 LR2 ; SET LR5 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR10 CR0 {{ tag }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.KP }}.H ; INC LR5 2 ; BEQ LR10 CR1 {{ tag }}_max_last ;;
{{ tag }}_max:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.KP }}.H ; INC LR5 1 ; BLT.S LR5 LR10 {{ tag }}_max ;;
{{ tag }}_max_last:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; B {{ tag }}_max_done ;;
{{ tag }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ;;
{{ tag }}_max_done:
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR0 ;;
    SET LR12 LR11 ;;
    INC LR12 128 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ; SET LR4 LR2 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
{{ imm('LR14',5) }}
{{ imm('LR1',12) }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR7 LR14 ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ; BEQ LR10 CR0 {{ tag }}_exp_last ;;
{{ tag }}_exp:
{{ exponent(ds,tag ~ '_exp') }}
{{ tag }}_exp_last:
{{ exponent(ds) }}

    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
{{ clear() }}
{{ tag }}_sum:
{{ weights(ds,loop_tag=tag ~ '_sum') }}
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR1 ;;
{{ lut(cr.lut_reciprocal) }}
    ACTIVATE.QUANTIZE reciprocal {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ imm('LR1',7) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ seed_q }} ; ACC.ADD.FIRST ;;
{{ imm('LR1',13) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
{% for i in range(1) %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
{% endfor %}
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR12 ;;
    SUB LR4 LR2 {{ cr.KP }}.H ; SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
{{ tag }}_out:
{{ weights(ds,true,save=true) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.KP }}.H ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 {{ tag }}_out ;;
{% endmacro %}
{# Columns run in order (h, chunk): the full chunks of a column group first,
   then its last chunk. LR2 steps one column at a time; at the end of a batch
   block it jumps over the block's rows. #}
batch:
    SET LR3 CR0 ; BEQ LR8 CR0 tail_tile ;;
full_tile:
{{ tile('full',full) }}
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 LR8 full_tile ;;
tail_tile:
{{ tile('tail',tail) }}
    INC LR2 1 ;;
    BLT.S LR2 LR9 batch ;;
{# Next batch block: its first column is (b+1) * n * H * K. #}
    ADD LR2 LR2 {{ cr.rg }} ; ADD LR9 LR9 {{ cr.rg }} ;;
    ADD LR9 LR9 {{ cr.KP }}.H ;;
    BLT.S LR2 {{ cr.M }} batch ;;
    HALT ;;
