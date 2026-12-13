{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}
{% macro mul(scale, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}

    SET LR0 CR0 ;;
    SET LR8 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    {# LR12 comes from the stored reduction-axis length. Reserve four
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
batch:
    SET LR13 LR11 ;;
tile:
    SET LR9 CR0 ;; INC LR9 128 ;;
    BNE LR13 CR1 gather_count_ready ;;
    SET LR9 LR2 ; SET LR6 LR11 ;; DEC LR6 1 ;;
gather_tail_count:
    BEQ LR6 CR0 gather_count_ready ;;
    DEC LR9 128 ; DEC LR6 1 ; B gather_tail_count ;;
gather_count_ready:
    SET LR5 LR12 ; SET LR7 CR0 ;;
    ADD LR5 LR5 LR14 ;;
gather_row:
    {# Transpose the writer's inner-lane rows into reduction vectors. #}
    SET LR6 CR0 ; SET LR4 LR8 ;;
gather_column:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR6 {{ cr.lanes }}.H ; ADD LR4 LR4 LR10 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR9 gather_column ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.work }} LR5 ; INC.MODP2 LR7 CR1 7 ;;
    ADD LR6 LR12 LR12 ; INC LR5 1 ;; ADD LR6 LR6 LR14 ;;
    BGE.S LR5 LR6 gather_done ;;
    BNZ LR7 gather_row ;;
    INC LR8 1 ; B gather_row ;;
gather_done:
    SUB LR8 LR8 LR10 ;;
    INC LR8 1 ;;
    SET LR9 CR0 ; SET LR4 LR12 ;; INC LR9 128 ;;
    ADD LR4 LR4 LR14 ; SET LR5 LR12 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ mul('CR1',qi) }} ; ACC.MAX.FIRST ; INC LR4 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 max_done ;;
max_more:
    LD.MULT R0 LR4 {{ cr.work }} ; DEC LR5 1 ;;
    {{ mul('CR1',qi) }} ; ACC.MAX ; INC LR4 1 ; BGT.S LR5 CR0 max_more ;;
max_done:
    {# Save a second piece to compensate for re-encoding the maximum. #}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    SET LR6 CR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ; ADD LR7 LR9 LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR7 ; SET LR4 LR12 ; SET LR5 LR12 ;;
    ADD LR4 LR4 LR14 ;;
    SET LR6 LR14 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ mul(cr.log2e,qi) }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR7 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 exp_loop ;;
    {# Share the column maximum across both levels: adding shifted block
       sums is equivalent to taking LSE of the individual block LSEs. #}
    SET LR6 LR14 ; SET LR7 LR12 ;;
block_sum:
    SET LR5 LR1 ; SET LR4 LR6 ;;
    BLE.S LR1 LR7 block_count_ready ;;
    SET LR5 LR7 ;;
block_count_ready:
    SUB LR7 LR7 LR5 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ; INC LR4 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 block_store ;;
    LD.MULT R0 LR4 {{ cr.work }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 block_last ;;
block_more:
    {# The branch tests the pre-decrement count; the prefetched last row is drained below. #}
    {{ mul('CR1',u) }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} ; DEC LR5 1 ; BGT.S LR5 CR1 block_more ;;
block_last:
    {{ mul('CR1',u) }} ; ACC.ADD ; INC LR4 1 ;;
block_store:
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    SET LR6 LR4 ; BGT.S LR7 CR0 block_sum ;;

    SET LR6 LR14 ; ADD LR7 LR14 LR12 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ; ADD LR6 LR6 LR1 ;;
    BGE.S LR6 LR7 sum_done ;;
merge:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD ; ADD LR6 LR6 LR1 ;;
    BLT.S LR6 LR7 merge ;;
sum_done:
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR5 ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
octave:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ full }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,u) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR5 ; BLT.S LR4 LR14 octave ;;
    SET LR4 CR0 ;;
    INC LR4 5 ; ADD LR7 LR9 LR9 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
log:
{% for j in range(4) %}
    INC LR4 1 ; {{ mul(cr['w' ~ j],u) }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.work }} ;;
{% endfor %}
    BLT.S LR4 LR14 log ;;
    MULT.EE LR9 {{ cr.w1 }} 0 LR0 {{ full }} {{ u }} ; ACC.ADD ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR4 LR10 ;;
{% for i in range(7) %}
    ADD LR4 LR4 LR4 ;;
{% endfor %}
    ADD LR8 LR8 LR4 ;;
    B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR3 ; DEC LR15 1 ;;
    BEQ LR15 CR0 exit ;;
    INC LR3 1 ; SET LR4 LR11 ; SET LR5 LR2 ;;
    DEC LR4 1 ;;
batch_skip_tiles:
    BEQ LR4 CR0 batch_advance ;;
    DEC LR5 128 ; DEC LR4 1 ; B batch_skip_tiles ;;
batch_advance:
    ADD LR8 LR8 LR10 ; DEC LR5 1 ; BGT.S LR5 CR0 batch_advance ;;
    B batch ;;
exit:
    HALT ;;
