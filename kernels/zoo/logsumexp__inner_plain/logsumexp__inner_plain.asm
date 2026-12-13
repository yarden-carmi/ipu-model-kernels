{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set u = cr.work_qf ~ '.L' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}
{% macro mul(scale, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}
{% macro store(active) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ active }} {{ qo }} {{ cr.out0 }} LR3 ;;{% endmacro %}

    SET LR0 CR0 ;;
    SET LR8 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    {# LR12 is the runtime reduction length. Reserve four
       log-basis rows for each extra octave required by that length. #}
    DEC LR4 1 ; SET LR14 CR1 ; SET LR7 CR1 ;;
    INC LR14 8 ; BGE.S LR7 LR12 lut ;;
count_octaves:
    ADD LR7 LR7 LR7 ; INC LR14 4 ;;
    BLT.S LR7 LR12 count_octaves ;;
lut:
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{# In a partial tile, exclude padding from every scratch row's NX8 scale,
   not just the final output. MULT still operates independently per lane. #}
{% macro reduce_tile(suffix, active) %}
    ADD LR4 LR12 LR14 ; SET LR5 LR12 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ mul('CR1',qi) }} ; ACC.MAX.FIRST ; INC LR4 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 max_done_{{ suffix }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 max_last_{{ suffix }} ;;
max_more_{{ suffix }}:
    {{ mul('CR1',qi) }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} ; DEC LR5 1 ; BGT.S LR5 CR1 max_more_{{ suffix }} ;;
max_last_{{ suffix }}:
    {{ mul('CR1',qi) }} ; ACC.MAX ;;
max_done_{{ suffix }}:
    {# Save a second piece to compensate for re-encoding the maximum. #}
    ACTIVATE.QUANTIZE identity {{ active }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    SET LR6 CR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ active }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ; ADD LR7 LR9 LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ active }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR7 ; ADD LR4 LR12 LR14 ; SET LR5 LR12 ;;
    SET LR6 LR14 ;;
exp_loop_{{ suffix }}:
    LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ mul(cr.log2e,qi) }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR7 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ active }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 exp_loop_{{ suffix }} ;;
    {# Keep the whole shifted sum in the accumulator. Re-encoding block
       sums would round small columns against unrelated large columns. #}
    SET LR6 LR14 ; SET LR5 LR12 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ; INC LR6 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 sum_done_{{ suffix }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 sum_last_{{ suffix }} ;;
sum_more_{{ suffix }}:
    {{ mul('CR1',u) }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.work }} ; DEC LR5 1 ; BGT.S LR5 CR1 sum_more_{{ suffix }} ;;
sum_last_{{ suffix }}:
    {{ mul('CR1',u) }} ; ACC.ADD ;;
sum_done_{{ suffix }}:
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ active }} {{ u }} {{ cr.work }} LR5 ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
octave_{{ suffix }}:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ active }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,u) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ active }} {{ u }} {{ cr.work }} LR5 ; BLT.S LR4 LR14 octave_{{ suffix }} ;;
    SET LR4 CR0 ;;
    INC LR4 5 ; ADD LR7 LR9 LR9 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
log_{{ suffix }}:
{% for j in range(4) %}
    INC LR4 1 ; {{ mul(cr['w' ~ j],u) }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.work }} ;;
{% endfor %}
    BLT.S LR4 LR14 log_{{ suffix }} ;;
    MULT.EE LR9 {{ cr.w1 }} 0 LR0 {{ full }} {{ u }} ; ACC.ADD ;;
    MULT.EE LR9 {{ cr.w2 }} 0 LR0 {{ full }} {{ u }} ; ACC.SUB ;;
{% endmacro %}
batch:
    SET LR13 LR11 ;;
tile:
    SET LR9 CR0 ;; INC LR9 128 ;;
    BNE LR13 CR1 gather_ready ;;
    SET LR9 LR1 ;;
gather_ready:
    SET LR7 CR0 ; SET LR4 LR8 ; ADD LR5 LR12 LR14 ;;
gather_row:
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
gather_column:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR6 {{ cr.work_qf }}.H ; ADD LR4 LR4 LR10 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR9 gather_column ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.work }} LR5 ; INC.MODP2 LR7 CR1 7 ;;
    INC LR5 1 ; ADD LR6 LR12 LR14 ;;
    ADD LR6 LR6 LR12 ;;
    BGE.S LR5 LR6 gather_done ;;
    SET LR4 LR8 ; BNZ LR7 gather_row ;;
    INC LR8 1 ; SET LR4 LR8 ; B gather_row ;;
gather_done:
    SUB LR8 LR8 LR10 ;;
    INC LR8 1 ;;
    SET LR9 CR0 ;; INC LR9 128 ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 tile_tail ;;
    {{ reduce_tile('full', full) }}
    {{ store(full) }}
    INC LR3 1 ; ADD LR8 LR8 LR2 ;;
    B tile ;;
tile_tail:
    {{ reduce_tile('tail', tail) }}
    {{ store(tail) }}
    DEC LR15 1 ;;
    BEQ LR15 CR0 exit ;;
    INC LR3 1 ; SET LR4 LR1 ;;
batch_advance:
    ADD LR8 LR8 LR10 ; DEC LR4 1 ; BGT.S LR4 CR1 batch_advance ;;
    B batch ;;
exit:
    HALT ;;
