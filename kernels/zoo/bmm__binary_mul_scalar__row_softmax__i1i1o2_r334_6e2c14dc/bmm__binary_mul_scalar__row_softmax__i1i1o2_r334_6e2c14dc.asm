{# Work rows 0..2: scalar factors, 16..143: normalized B,
   144..271: transpose tiles, 1798 onward: scaled A. #}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(5) %}
    {{ 'INC LR0 1 ;' if i else '' }} LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
head:
    SET LR9 CR0 ; SET LR15 {{ cr.size_pair }}.H ;;
b_tile:
    SET LR4 {{ cr.size_pair }}.L ; ADD LR5 LR2 LR9 ; SET LR6 LR1 ;;
    SET LR7 {{ cr.byte_hi }}.H ; SET LR8 CR0 ; SET LR12 CR1 ;;
    DEC LR7 1 ; INC LR8 16 ; INC LR12 1 ;;
    SUB LR5 LR5 {{ cr.strides }}.H ;;
normalize:
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; ADD LR5 LR5 {{ cr.strides }}.H ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR0 {{ cr.ds_pair }}.L ;;
    MULT.RC.VE LR0 {{ cr.neg_one }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR0 {{ cr.ds_pair }}.L ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.pack_fmt }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR10 CR1 ; SET LR11 CR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.pack_fmt }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; ACTIVATE.QUANTIZE reciprocal {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR11 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR8 ; LD.MULT R0 LR11 {{ cr.work }} ; INC LR10 1 ;;
    SET LR10 {{ cr.strides }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    BEQ LR10 CR1 scale_a_last ;;
scale_a:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR7 ; INC LR7 1 ; INC LR6 1 ; DEC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BNE LR10 LR12 scale_a ;;
scale_a_last:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR7 ; INC LR7 1 ; INC LR6 1 ;;
    DEC LR4 1 ; BNE LR4 CR1 normalize ;;

    SET LR10 CR0 ; SET LR12 CR0 ;
    SET LR13 CR0 ;;
    INC LR10 144 ; INC LR13 128 ;;
octets:
    SET LR4 {{ cr.byte_lo }} ; SET LR5 {{ cr.byte_hi }} ; SET LR8 CR0 ;;
    ADDB LRD4 LR12 ; INC LR8 15 ; SET LR11 {{ cr.size_pair }}.L ;;
interlace:
    SET LR6 {{ cr.byte_lo }} ; SET LR7 {{ cr.byte_hi }} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
{% for j in range(8) %}
    {{ 'ADDBI LRD6 8 ; ADDBI LRD4 -8 ;' if j else '' }} MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD6 8 ; ADDBI LRD4 8 ; {{ 'INC LR8 1 ; LD.MULT.CYCLIC LR8 ' ~ cr.work ~ ' LR0 ;' if j < 7 else '' }} MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; {% if j == 7 %} ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR10 ; {% endif %} ;;
{% endfor %}
    INC LR10 1 ; DEC LR11 8 ; ADDBI LRD4 -8 ;;
    BNE LR11 CR0 interlace ;;
    INC LR12 16 ;;
    BEQ LR12 LR13 transpose_ready ;;
    BLT.S LR12 LR15 octets ;;

transpose_ready:
    SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR8 144 ;;
column:
    SET LR4 {{ cr.byte_lo }} ; SET LR5 {{ cr.byte_hi }} ; SET LR10 LR8 ; MULT.EE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(4) %}
    ADD LR4 LR4 LR4 ; ADD LR5 LR5 LR5 ; {{ 'LD.MULT.CYCLIC LR10 ' ~ cr.work ~ ' LR0 ;' if i == 0 else '' }} ;;
{% endfor %}
    ADDB LRD4 LR13 ; SET LR6 {{ cr.byte_lo }} ; SET LR7 {{ cr.byte_hi }} ;;
    SET LR11 {{ cr.size_pair }}.L ; SET LR12 CR0 ;;
    INC LR12 8 ;;
    DEC LR11 8 ; BEQ LR11 LR12 gathered_single ;;
    DEC LR11 8 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; BEQ LR11 LR12 gathered ;;
gather:
    DEC LR11 8 ; INC LR10 1 ; ADDBI LRD6 8 ; LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; BNE LR11 LR12 gather ;;
gathered:
    ADDBI LRD6 8 ;;
gathered_single:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ACTIVATE.QUANTIZE identity {{ cr.pack_fmt }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; SET LR11 CR1 ;;
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR12 {{ cr.strides }}.L ; SET LR4 {{ cr.byte_hi }}.H ; INC LR11 1 ;;
    ADD LR12 LR12 {{ cr.byte_hi }}.H ; SET LR5 LR4 ; SET LR6 {{ cr.size_pair }}.L ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    SET LR7 CR0 ; DEC LR12 1 ;;
output_tile:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR5 LR5 {{ cr.strides }}.L ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
reduce:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.strides }}.L ; INC LR7 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ; BNE LR6 LR11 reduce ;;
    INC LR4 1 ; INC LR3 1 ; INC LR7 1 ; MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ LR4 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR5 LR4 ; SET LR6 {{ cr.size_pair }}.L ; SET LR7 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ; B output_tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; DEC LR15 1 ; INC.MODP2 LR13 CR1 4 ; BEQ LR15 CR1 next_head ;;
    BNE LR13 CR0 column ;;
    SET LR8 LR10 ; SET LR11 CR0 ;;
    INC LR8 1 ; INC LR11 144 ;;
    ADD LR11 LR11 {{ cr.size_pair }}.L ;;
    BNE LR8 LR11 column ;;
    INC LR9 1 ; B b_tile ;;
next_head:
    DEC LR14 1 ; SET LR4 {{ cr.size_pair }}.L ; BEQ LR14 CR1 done ;;
head_advance:
    ADD LR1 LR1 {{ cr.strides }}.L ; ADD LR2 LR2 {{ cr.strides }}.H ; DEC LR4 1 ; BNE LR4 CR1 head_advance ;;
    B head ;;
done:
    HALT ;;
