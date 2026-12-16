    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR9 CR0 ;;
    {% for bit in range(m.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD LR10 LR10 LR10 ;;{% endif %}
    {% if (m // 2**bit) % 2 %}INC LR10 1 ;;{% endif %}
    {% endfor %}
    SET LR11 {{cr.nt}} ;;
    DEC LR11 1 ; DEC LR10 1 ;;
    SET LR14 CR0 ;;
    {% for bit in range(k.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD LR14 LR14 LR14 ;;{% endif %}
    {% if (k // 2**bit) % 2 %}INC LR14 1 ;;{% endif %}
    {% endfor %}
    DEC LR14 2 ; SET LR15 {{cr.nt}} ;;
    ADD LR15 LR15 {{cr.nt}} ;;
    DEC LR15 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
row:
    SET LR5 CR0 ;;
tile:
    ADD LR6 LR1 LR4 ; SET LR8 CR0 ; ADD LR7 LR5 LR5 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ADD LR6 LR6 {{cr.mt}} ; INC LR8 1 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    ADD LR7 LR7 LR15 ;;
dot:
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ADD LR6 LR6 {{cr.mt}} ; ADD LR7 LR7 LR15 ; INC LR8 1 ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 LR14 dot ;;
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
    SET LR6 CR0 ; LD.MULT R0 LR6 {{cr.guard}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.sizes}}.L {{cr.qf_guard}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{cr.sizes}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR0 ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{cr.guard}} ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.sizes}}.L {{cr.qf_guard}}.L ; ACC.ADD ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.sizes}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR0 ; LD.MULT R0 LR6 {{cr.guard}} ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    {% if n % 128 %}BEQ LR5 LR11 last ;;{% endif %}
    ACTIVATE.QUANTIZE generic {{cr.sizes}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
last:
    ACTIVATE.QUANTIZE generic {{cr.sizes}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
stored:
    INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR11 tile ;;
    INC LR3 1 ; INC LR12 1 ; BEQ LR12 LR10 row_done ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR3 LR13 row ;;
    SET LR3 CR0 ; INC LR4 1 ; B row ;;
row_done:
    ADD LR1 LR1 {{cr.astep}} ; INC LR9 1 ; BLT.S LR9 {{cr.batch}} batch ;;
    HALT ;;
