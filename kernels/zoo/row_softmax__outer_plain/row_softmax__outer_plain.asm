{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set w = cr.scratch_qf ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set k = (in0_d2 + 127) // 128 %}
{% set ok = (n + 127) // 128 %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table) %}
    SUB LR4 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}

{% macro copy_rows(label, ds) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.out_k }} ; LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ; BLT.S LR4 LR8 {{ label }} ;;
{% endmacro %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ value }} ;;
{% endmacro %}

{# Each stage swaps the low lane bit into the high row bit, and the
   low row bit into the high lane bit. The two loaded rows serve both
   outputs before being replaced. Stage one also applies the reciprocal. #}
{% macro transpose(stage, src, start, dst, offset, direct=false) %}
    SET LR4 {{ start }} ; SET LR11 CR1 ;;
{% if direct %}
    ADD LR9 LR7 LR6 ;;
    SUB LR9 LR9 {{ cr.out_k }} ;;
    SET LR10 LR9 ; DEC LR4 1 ;;
    INC LR10 {{ 64 * ok }} ;;
{% else %}
{{ imm('LR9',offset-1) }}
    ADD LR10 LR9 LR2 ; DEC LR4 1 ;;
{% endif %}
    LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ src }} ; INC LR4 1 ;;
{% if stage == 1 and n < 128 and n % 2 == 0 and n // 2 > 32 %}
{{ imm('LR8',n // 2) }}
{% endif %}
{% if stage == 6 and n == 64 and in0_d2 <= 64 %}
    SET LR8 LR2 ;;
    DEC LR8 1 ;;
{% endif %}
s{{ stage }}:
{% if stage == 1 and n < 128 and n % 2 == 0 and n // 2 <= 32 %}
{% for iteration in range(n // 2) %}
{% for odd in [false,true] %}
{% for hi in [false,true] %}
    MULT.RC.VV LR0 {{ 'R1' if hi else 'R0' }} 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 {{ 'on_inv' if odd else 'on' }} off {{ 'LR13' if hi else 'LR0' }}{% if hi %} ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} {{ 'LR10' if odd else 'LR9' }} ; INC {{ 'LR10' if odd else 'LR9' }} 1{% endif %}{% if odd %} ; LD.MULT {{ 'R1' if hi else 'R0' }} LR4 {{ src }} ; INC LR4 1{% if hi %} ; INC LR11 1{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endfor %}
{% elif (stage in [2,3,4] and n == 50) or (stage in [2,3,4,5] and n == 64) %}
{% set active = (n + 2 ** stage - 1) // (2 ** stage) %}
{% set groups = 2 ** (stage - 1) %}
{% set halfgroup = 64 // groups %}
{% for group in range(groups) %}
    SET LR8 CR0 ; SET LR11 CR1 ;;
    INC LR8 {{ active }} ;;
s{{ stage }}_active_{{ group }}:
{# The first active transpose group has a short fixed trip count. #}
{% for iteration in range(active if n == 50 and stage == 2 else 1) %}
{% for odd in [false,true] %}
{% for hi in [false,true] %}
    MULT.VE {{ 'LR1' if hi else 'LR0' }} CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 {{ 'on_inv' if odd else 'on' }} off {{ 'LR13' if hi else 'LR0' }}{% if hi %} ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} {{ 'LR10' if odd else 'LR9' }} ; INC {{ 'LR10' if odd else 'LR9' }} 1{% endif %}{% if odd %} ; LD.MULT {{ 'R1' if hi else 'R0' }} LR4 {{ src }} ; INC LR4 1{% if hi %} ; INC LR11 1{% if not (n == 50 and stage == 2) %} ; BLT.S LR11 LR8 s{{ stage }}_active_{{ group }}{% endif %}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endfor %}
{% if (n == 64 and stage < 5) or (n == 50 and stage in [3,4]) %}
    INC LR9 {{ halfgroup-active }} ; INC LR10 {{ halfgroup-active }} ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
    INC LR8 {{ halfgroup-active }} ; SET LR11 CR1 ;;
s{{ stage }}_zero_{{ group }}:
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR10 ; INC LR10 1 ; INC LR11 1 ; BLT.S LR11 LR8 s{{ stage }}_zero_{{ group }} ;;
{% endif %}
{% if not loop.last %}
    INC LR4 {{ 2*(halfgroup-active)-2 }} ;;
    LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ src }} ; INC LR4 1 ;;
{% endif %}
{% endfor %}
{% elif stage == 6 and n == 64 and in0_d2 <= 64 %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR0 ; INC LR4 2 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR13 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on_inv off LR0 ; LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on_inv off LR13 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR10 ; INC LR10 1 ; LD.MULT R1 LR4 {{ src }} ; INC LR4 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR10 ; INC LR10 1 ; INC LR11 2 ; BLT.S LR11 LR8 s{{ stage }} ;;
{% elif stage == 6 and n == 50 and in0_d2 == 50 %}
    SET LR8 LR2 ;;
    DEC LR8 28 ;;
s6_both:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR0 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR13 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on_inv off LR0 ; LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on_inv off LR13 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR10 ; INC LR10 1 ; LD.MULT R1 LR4 {{ src }} ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR8 s6_both ;;
s6_even:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR0 ; LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR13 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ; LD.MULT R1 LR4 {{ src }} ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR2 s6_even ;;
{% else %}
{% for odd in [false,true] %}
{% for hi in [false,true] %}
    {% if stage == 1 %}MULT.RC.VV LR0 {{ 'R1' if hi else 'R0' }} 0 LR0 {{ f }} {{ w }}{% else %}MULT.VE {{ 'LR1' if hi else 'LR0' }} CR1 0 LR0 {{ f }} {{ w }}{% endif %} ; ACC.STRIDE 16 {{ 'on_inv' if odd else 'on' }} off {{ 'LR13' if hi else 'LR0' }}{% if hi %} ; ACTIVATE.QUANTIZE {{ act if direct else 'identity' }} {{ f }} {{ qo if direct else w }} {{ dst }} {{ 'LR10' if odd else 'LR9' }} ; {{ 'ADD' if direct else 'INC' }} {{ 'LR10' if odd else 'LR9' }} {{ ('LR10' if odd else 'LR9') ~ ' ' ~ cr.out_k if direct else '1' }}{% endif %}{% if odd %} ; LD.MULT {{ 'R1' if hi else 'R0' }} LR4 {{ src }} ; INC LR4 1{% if hi %} ; INC LR11 1 ; BLT.S LR11 {{ 'LR8' if stage == 1 and n < 128 and n % 2 == 0 else 'LR2' }} s{{ stage }}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% if stage == 1 and n < 128 and n % 2 == 0 and n != 64 %}
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ;;
s1_zero:
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR9 ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ dst }} LR10 ; INC LR10 1 ; INC LR11 1 ; BLT.S LR11 LR2 s1_zero ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
{{ imm('LR1',128) }}
{{ imm('LR2',64) }}
{{ imm('LR13',2) }}
    SET LR12 CR1 ;;
tile:
{{ lut(cr.lut_exp2) }}
    SET LR4 LR3 ; SET LR5 CR1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX.FIRST{% if n > 1 %} ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }}{% endif %} ;;
{% if n > 2 %}
    SUB LR8 LR15 CR1 ;;
    DEC LR8 1 ;;
max_loop:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; INC LR5 1 ; BLT.S LR5 LR8 max_loop ;;
{% endif %}
{% if n > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR0 ; SUB LR4 LR3 {{ cr.K }} ; SET LR5 CR0 ;;
    SUB LR8 LR15 CR1 ; DEC LR5 1 ;;
    DEC LR8 1 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ;;
{% if n <= 32 %}
{% for i in range(n) %}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR1 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ w }} {{ cr.exps }} LR5 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; INC LR5 1 ;;
{% endfor %}
{% else %}
exp_loop:
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR1 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ w }} {{ cr.exps }} LR5 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; INC LR5 1 ; BLT.S LR5 LR8 exp_loop ;;
{% endif %}

{{ lut(cr.lut_reciprocal) }}
    SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST{% if n > 1 %} ; LD.MULT R0 LR5 {{ cr.exps }} ; INC LR5 1{% endif %} ;;
{% if n > 2 %}
sum_loop:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.exps }} ; INC LR5 1 ; BLT.S LR5 LR8 sum_loop ;;
{% endif %}
{% if n > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE reciprocal {{ f }} {{ w }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% if n % 128 and not (n < 128 and n % 2 == 0) %}
{{ imm('LR8',ok*128-2) }}
    SUB LR5 LR15 CR1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ;;
pad_loop:
    ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.exps }} LR5 ; INC LR5 1 ; BLT.S LR5 LR8 pad_loop ;;
{% endif %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
chunk:
{{ transpose(1,cr.exps,'LR5',cr.tmp,2) }}
{% for stage in range(2,7) %}
{{ imm('LR8',2 if stage % 2 == 0 else 130) }}
{{ transpose(stage,cr.tmp,'LR8',cr.tmp,130 if stage % 2 == 0 else 2) }}
{% endfor %}
{{ imm('LR8',130) }}
{% if in0_d2 <= 64 and n <= 128 %}
    SET LR4 LR8 ; ADD LR9 LR7 LR6 ;;
    SUB LR9 LR9 {{ cr.out_k }} ; DEC LR4 1 ; SET LR11 CR0 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
{{ imm('LR8',in0_d2-1) }}
last_short:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR0 ; LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ w }} ; ACC.STRIDE 16 on off LR13 ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.out_k }} ; LD.MULT R1 LR4 {{ cr.tmp }} ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR8 last_short ;;
{% elif in0_d2 % 128 == 0 and n % 128 == 0 %}
{{ transpose(7,cr.tmp,'LR8',cr.out0,0,true) }}
{% else %}
{{ transpose(7,cr.tmp,'LR8',cr.tmp,2) }}
    ADD LR9 LR7 LR6 ;;
    SUB LR9 LR9 {{ cr.out_k }} ; SET LR4 CR1 ;;
{{ imm('LR8',129) }}
{% if in0_d2 % 128 %}
    BNE LR12 {{ cr.K }} copy_setup ;;
{{ imm('LR8',1 + in0_d2 % 128) }}
copy_setup:
{% endif %}
{% if n % 128 and ok > 1 %}
    SUB LR11 {{ cr.out_k }} CR1 ;;
    BEQ LR6 LR11 copy_tail_setup ;;
{{ copy_rows('copy_full',f) }}
    BEQ CR0 CR0 copy_done ;;
copy_tail_setup:
{% endif %}
{{ copy_rows('copy_tail',tail) }}
copy_done:
{% endif %}
    INC LR5 128 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out_k }} chunk ;;
    BEQ LR12 {{ cr.K }} next_group ;;
    INC LR3 1 ; INC LR7 {{ 128*ok }} ; INC LR12 1 ; BEQ CR0 CR0 tile ;;
next_group:
    INC LR3 {{ (n-1)*k+1 }} ; INC LR7 {{ ((in0_d2-1)%128+1)*ok }} ; SET LR12 CR1 ;;
    BLT.S LR3 LR14 tile ;;
    HALT ;;
