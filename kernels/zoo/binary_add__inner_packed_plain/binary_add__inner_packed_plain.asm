    {% set packv = 128 // in0_d3 if in0_d3 <= 128 else 1 %}
    {% set groups = (in0_d2 + packv - 1) // packv %}
    {% set rem = in0_d2 % packv %}
    {% set main_groups = groups - (1 if rem else 0) %}
    {% set chunks_w = (in0_d3 + 127) // 128 %}
    {% set total_rows_in = in0_d0 * in0_d1 * groups * ((in0_d3 * packv + 127) // 128) %}
    {% macro load_in() %}
        LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR7 ; SET LR0 CR0 ;;
    {% endmacro %}
    {% macro item(ds, last_in_row, first_in_row) %}
        MULT.RC.VE LR0 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; INC LR3 1 {% if first_in_row %} ; INC LR1 1 {% endif %} ;;
        MULT.VE LR8 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR0 {{ in0_d3 }} {% if last_in_row %} ; INC LR4 1 ; BLT.S LR4 {{ cr.loop_last }} row_loop {% endif %} ;;
    {% endmacro %}
    {% if in0_d0 == 1 and in0_d3 <= 128 and rem == 0 %}
        SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
        SET LR7 CR0 ; SET LR8 CR0 ; SET LR0 CR0 ;;
        INC LR8 128 ; DEC LR3 1 ;;
        LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR7 ;;
        {% if total_rows_in > 1 %}
    fast_loop:
            {% for p in range(packv) %}
        MULT.RC.VE LR0 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; INC LR3 1 {% if p == 0 %} ; INC LR1 1 {% endif %} ;;
        MULT.VE LR8 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 {% if p < packv - 1 %} ; INC LR0 {{ in0_d3 }} {% else %} ; SET LR0 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR7 ; BLT.S LR1 {{ cr.fast_last }} fast_loop {% endif %} ;;
            {% endfor %}
        {% endif %}
        {% for p in range(packv) %}
        MULT.RC.VE LR0 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; INC LR3 1 ;;
        MULT.VE LR8 CR1 0 LR7 {{ cr.ds_full }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR0 {{ in0_d3 }} ;;
        {% endfor %}
        HALT ;;
    {% else %}
        SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
        SET LR7 CR0 ; SET LR8 CR0 ; SET LR0 CR0 ;;
        SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
        INC LR8 128 ; DEC LR3 1 ;;
    d1_loop:
        SET LR5 CR0 ;;
    d0_loop:
        SET LR4 CR0 ;;
    {% if in0_d3 <= 128 %}
        {% if main_groups > 0 %}
    row_loop:
            {{ load_in() }}
            {% for p in range(packv) %}
            {{ item(cr.ds_tail ~ '.L', p == packv - 1, p == 0) }}
            {% endfor %}
        {% endif %}
        {% if rem > 0 %}
            {{ load_in() }}
            {% for p in range(rem) %}
            {{ item(cr.ds_tail ~ '.L', False, p == 0) }}
            {% endfor %}
        {% endif %}
    {% else %}
    row_loop:
        {% for c in range(chunks_w) %}
            {{ load_in() }}
            {{ item((cr.ds_tail if c == chunks_w - 1 else cr.ds_full) ~ '.L', c == chunks_w - 1, True) }}
        {% endfor %}
    {% endif %}
        INC LR5 1 ;;
        BLT.S LR5 {{ cr.d0_total }} plane_next_d0 ;;
        SET LR5 CR0 ; ADD LR1 LR1 {{ cr.step_wrap }} ;;
        INC LR6 1 ;;
        BLT.S LR6 {{ cr.d1_total }} d1_loop ;;
        HALT ;;
    plane_next_d0:
        ADD LR1 LR1 {{ cr.step_d0 }} ;;
        BLT.S LR7 {{ cr.d1_total }} d0_loop ;;
    {% endif %}
