{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}

    SET LR0 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SET LR13 LR14 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
row:
    SET LR4 LR8 ; SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BEQ LR10 CR1 max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR4 1 ; INC LR5 1 ;;
max_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    ADD LR6 LR5 CR1 ;;
    BEQ LR6 LR10 max_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.MAX LR0 {{ full }} ; INC LR4 1 ; INC LR5 1 ; BEQ CR0 CR0 max_loop ;;
max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ qi }} ; AGG.MAX LR0 {{ tail }} ; BEQ CR0 CR0 max_done ;;
max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ qi }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_done:
    SET LR7 CR1 ; ACTIVATE.QUANTIZE identity {{ cr.scalar }}.L {{ q }} {{ cr.work }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.work }} ; SET LR4 LR8 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 68 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    SET LR7 CR0 ;; INC LR7 128 ;;
    ADD LR7 LR5 CR1 ;;
    BEQ LR7 LR10 exp_tail ;;
    SET LR7 CR0 ;; INC LR7 128 ;;
    MULT.EE LR7 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR6 ; INC LR5 1 ;;
    INC LR6 1 ; BEQ CR0 CR0 exp_loop ;;
exp_tail:
    SET LR7 CR0 ;; INC LR7 128 ;;
    MULT.EE LR7 {{ cr.log2e }} 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ u }} {{ cr.work }} LR6 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 68 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    BEQ LR10 CR1 sum_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ u }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 LR10 sum_done ;;
sum_loop:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    ADD LR7 LR5 CR1 ;;
    BEQ LR7 LR10 sum_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ u }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR5 LR10 sum_loop ;;
sum_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ u }} ; AGG.SUM LR0 {{ tail }} ; BEQ CR0 CR0 sum_done ;;
sum_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ u }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
sum_done:
    SET LR6 CR0 ;;
    INC LR6 67 ; ACTIVATE.QUANTIZE identity {{ cr.scalar }}.L {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ; SET LR4 CR0 ;;
    INC LR4 3 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR0 ;;
    SET LR9 CR0 ; LD.MULT R1 LR0 {{ cr.work }} ;;
    INC LR9 128 ; SET LR5 CR0 ;;
    INC LR5 67 ;;
    SET LR7 CR0 ;; INC LR7 2 ;;
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
octave:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ;;
{% for j in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ u }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(5) %}{% for k in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ u }} ; ACC.ADD ;;
{% endfor %}{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.VE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ full }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 octave ;;
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    INC LR4 3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
log_loop:
{% for j in range(4) %}
    MULT.VE LR0 {{ cr['w' ~ j] }} 0 LR0 {{ full }} {{ u }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} {% if j == 3 %}; BLT.S LR4 LR5 log_loop{% endif %} ;;
{% endfor %}
{% for j in range(22) %}
    MULT.VE LR9 {{ cr.w0 }} 0 LR0 {{ full }} {{ u }} ; ACC.SUB ;;
{% endfor %}
    MULT.VE LR9 {{ cr.w0 }} 0 LR0 {{ full }} {{ u }} ; ACC.ADD ;;
    SET LR7 CR1 ; LD.MULT R1 LR7 {{ cr.work }} ;;
    INC LR7 127 ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.scalar }}.L {{ q }} {{ cr.work }} LR13 ;;
    ADD LR8 LR8 LR10 ; INC LR13 1 ; INC LR12 1 ;;
    BLT.S LR12 LR11 row ;;
    SET LR12 CR0 ; SET LR13 LR14 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
pack:
    LD.MULT R0 LR13 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.scalar }}.L {{ q }} ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; INC LR13 1 ; INC LR12 1 ;;
    INC LR4 1 ;;
    BEQ LR4 LR15 pack_store ;;
    BLT.S LR12 LR11 pack ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.H {{ qo }} {{ cr.out0 }} LR3 ; HALT ;;
pack_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; SET LR4 CR0 ;;
    INC LR3 1 ; BLT.S LR12 LR11 pack ;;
    HALT ;;
