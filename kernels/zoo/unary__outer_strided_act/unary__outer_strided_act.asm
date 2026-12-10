{% set X = in0_d1 %}
{% set Y = in0_d2 %}
{% set A = in0_d0 %}
{% if X >= 128 %}
    {% set R = A * Y * (X // 128) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if R > 1 %}
row_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.row_limit }} row_loop ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
{% else %}
    {% set S = 128 // X %}
    {% set seg_total = A * Y %}
    {% set full = seg_total // S %}
    {% set rem = seg_total % S %}
    {% if S <= 8 %}
        {% set slotreg = {0: "LR0", 128: "LR3", 256: "LR4", 384: "LR5"} %}
        {% set rcreg = {} %}
        {% for s in range(S) %}{% if s == 0 %}{% set _ = rcreg.update({0: "LR0"}) %}{% else %}{% set _ = rcreg.update({s: "LR" ~ (5 + s)}) %}{% endif %}{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    SET LR4 CR0 ;;
    INC LR4 128 ;;
    INC LR4 128 ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
    INC LR5 128 ;;
    INC LR5 128 ;;
    {% for s in range(1, S) %}
        {% set rcv = ((s % 4) * 128 - s * X) % 512 %}
    SET {{ rcreg[s] }} CR0 ;;
    {% for k in range(rcv // 128) %}
    INC {{ rcreg[s] }} 128 ;;
    {% endfor %}
    {% if rcv % 128 > 0 %}
    INC {{ rcreg[s] }} {{ rcv % 128 }} ;;
    {% endif %}
    {% endfor %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if full > 1 %}
row_loop:
    {% for s in range(S) %}
        {% set slot = (s % 4) * 128 %}
        {% set nslot = ((s + 1) % 4) * 128 %}
        {% if s == S - 1 %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.row_limit }} row_loop ;;
        {% else %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slotreg[nslot] }} ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    {% if full >= 1 %}
    {% for s in range(S) %}
        {% set nslot = ((s + 1) % 4) * 128 %}
        {% if s == S - 1 %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
        {% else %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slotreg[nslot] }} ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    {% if rem > 0 %}
    {% if full >= 1 %}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% endif %}
    {% for s in range(rem) %}
        {% set nslot = ((s + 1) % 4) * 128 %}
        {% if s == rem - 1 %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
        {% else %}
    MULT.RC.VE {{ rcreg[s] }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slotreg[nslot] }} ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    HALT ;;
    {% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ 128 - X }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if full > 1 %}
row_loop:
    {% for s in range(S) %}
        {% if s == S - 1 %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR3 CR0 ; BLT.S LR2 {{ cr.row_limit }} row_loop ;;
        {% else %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; INC.MODP2 LR4 LR5 9 ; INC.MODP2 LR3 LR6 9 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    {% if full >= 1 %}
    {% for s in range(S) %}
        {% if s == S - 1 %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
        {% else %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; INC.MODP2 LR4 LR5 9 ; INC.MODP2 LR3 LR6 9 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    {% if rem > 0 %}
    {% if full >= 1 %}
    INC LR1 1 ; SET LR4 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
    {% endif %}
    {% for s in range(rem) %}
        {% if s == rem - 1 %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
        {% else %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.{{ "ADD.FIRST" if s == 0 else "ADD" }} ; INC LR1 1 ; INC.MODP2 LR4 LR5 9 ; INC.MODP2 LR3 LR6 9 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
        {% endif %}
    {% endfor %}
    {% endif %}
    HALT ;;
    {% endif %}
{% endif %}
